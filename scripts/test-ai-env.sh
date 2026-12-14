#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
mkdir -p artifacts

python3 -I - <<'PY'
import json
import os
from html.parser import HTMLParser
from pathlib import Path
import re
import shlex
import subprocess
import tempfile
import unittest
import xml.etree.ElementTree as ET


ROOT = Path.cwd()
AI_SETTINGS = {
    "DEVEXPERT_API_KEY": "",
    "DEVEXPERT_BASE_URL": "https://inference.devexpert.io/v1",
    "DEVEXPERT_CHAT_MODEL": "chat",
    "FITOS_AI_ASSISTANT_ENABLED": "false",
    "FITOS_AI_PROVIDER": "real",
    "FITOS_AI_PLANNING_TIMEOUT_SECONDS": "15",
    "FITOS_AI_ANSWERING_TIMEOUT_SECONDS": "30",
}
FIXTURE_KEY = "fixture-devexpert-key-for-compose-test"


def as_mapping(value):
    if isinstance(value, dict):
        return value
    if isinstance(value, list):
        return dict(item.split("=", 1) for item in value)
    return {}


def compose_config(env_file):
    command = [
        "env", "-i", f"PATH={os.environ.get('PATH', '')}",
        f"HOME={os.environ.get('HOME', '')}",
        "docker", "compose", "--env-file", str(env_file),
        "config", "--format", "json",
    ]
    result = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    if result.returncode:
        raise AssertionError(f"docker compose config failed: {result.stderr.strip()}")
    return json.loads(result.stdout)


CADDYFILE = ROOT / "infra/Caddyfile"
ERRORS_DIR = ROOT / "infra/errors"
ERROR_PAGE = ERRORS_DIR / "proxy-error.html"
VOID_TAGS = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta",
             "source", "track", "wbr"}


def caddy_blocks(text):
    """Parse a Caddyfile into nested {"tokens", "children"} nodes, ignoring layout."""
    root = {"tokens": [], "children": []}
    stack = [root]
    for line in text.splitlines():
        tokens = shlex.split(line, comments=True)
        if not tokens:
            continue
        if tokens == ["}"]:
            stack.pop()
            continue
        opens = tokens[-1] == "{"
        node = {"tokens": tokens[:-1] if opens else tokens, "children": []}
        stack[-1]["children"].append(node)
        if opens:
            stack.append(node)
    if len(stack) != 1:
        raise AssertionError("unbalanced Caddyfile blocks")
    return root["children"]


def children(node, name):
    return [child for child in node["children"] if child["tokens"][0] == name]


def caddy_site():
    sites = [node for node in caddy_blocks(CADDYFILE.read_text()) if node["tokens"] == [":80"]]
    if len(sites) != 1:
        raise AssertionError("expected one :80 site in the Caddyfile")
    return sites[0]


def error_page_route(site):
    """Return the handle_errors block and its handle for the error page."""
    (errors,) = children(site, "handle_errors")
    (handle,) = children(errors, "handle")
    return errors, handle


class PageReader(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.elements = []
        self.open = []

    def handle_starttag(self, tag, attrs):
        element = {"tag": tag, "attrs": dict(attrs), "text": ""}
        self.elements.append(element)
        if tag not in VOID_TAGS:
            self.open.append(element)

    def handle_endtag(self, tag):
        while self.open:
            if self.open.pop()["tag"] == tag:
                break

    def handle_data(self, data):
        for element in self.open:
            element["text"] += data

    def find(self, tag):
        return [element for element in self.elements if element["tag"] == tag]

    def text(self, tag):
        return [" ".join(element["text"].split()) for element in self.find(tag)]


class AiEnvironmentTests(unittest.TestCase):
    def test_ai_settings_reach_only_the_backend(self):
        with tempfile.TemporaryDirectory() as directory:
            empty_file = Path(directory) / "empty.env"
            fixture_file = Path(directory) / "key.env"
            empty_file.write_text("")
            fixture_file.write_text(f"DEVEXPERT_API_KEY={FIXTURE_KEY}\n")
            for env_file, expected_key in ((empty_file, ""), (fixture_file, FIXTURE_KEY)):
                services = compose_config(env_file)["services"]
                backend_env = as_mapping(services["backend"].get("environment"))
                self.assertEqual(set(AI_SETTINGS), set(AI_SETTINGS) & set(backend_env))
                for name, default in AI_SETTINGS.items():
                    self.assertEqual(backend_env[name], expected_key if name == "DEVEXPERT_API_KEY" else default)

                for service_name, service in services.items():
                    environment = as_mapping(service.get("environment"))
                    build = service.get("build")
                    build_args = as_mapping(build.get("args")) if isinstance(build, dict) else {}
                    for name in (*environment, *build_args):
                        self.assertFalse(
                            name.startswith("NEXT_PUBLIC_") and ("AI" in name.upper() or "DEVEXPERT" in name.upper()),
                            f"{service_name} exposes {name}",
                        )
                    if service_name != "backend":
                        self.assertTrue(set(AI_SETTINGS).isdisjoint(environment), f"{service_name} environment")
                        self.assertTrue(set(AI_SETTINGS).isdisjoint(build_args), f"{service_name} build args")
                        self.assertNotIn(FIXTURE_KEY, json.dumps(service), service_name)

    def test_env_example_documents_the_settings_without_secrets(self):
        assignments = {}
        for line in (ROOT / ".env.example").read_text().splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            name, separator, value = line.partition("=")
            self.assertEqual(separator, "=", f"invalid .env.example line: {line}")
            self.assertNotIn(name, assignments, f"duplicate .env.example setting: {name}")
            assignments[name] = value

        self.assertTrue(set(AI_SETTINGS) <= set(assignments))
        self.assertEqual(assignments["DEVEXPERT_API_KEY"], "")
        for name, value in assignments.items():
            if name.upper().endswith("_KEY"):
                self.assertEqual(value, "", f"{name} contains a key")
            self.assertIsNone(
                re.search(r"sk-[A-Za-z0-9_-]{8,}|[A-Za-z0-9_-]{32,}", value),
                f"{name} contains a key-shaped token",
            )


    def test_seed_demo_script_is_a_posix_sh_executable(self):
        script = ROOT / "scripts/seed-demo.sh"
        self.assertTrue(script.is_file())
        self.assertTrue(os.access(script, os.X_OK))
        self.assertEqual(script.read_text().splitlines()[0], "#!/bin/sh")
        self.assertEqual(subprocess.run(["sh", "-n", str(script)]).returncode, 0)

    def test_seed_demo_script_sets_the_permission_only_for_its_run(self):
        variable = "FITOS_ALLOW_DEMO_SEED"
        for name in ("compose.yaml", ".env.example"):
            self.assertNotIn(variable, (ROOT / name).read_text(), name)
        with tempfile.TemporaryDirectory() as directory:
            fake = Path(directory) / "docker"
            log = Path(directory) / "calls.log"
            fake.write_text(
                "#!/bin/sh\n"
                f"printf '%s|%s\\n' \"$*\" \"${{{variable}:-unset}}\" >> '{log}'\n"
            )
            fake.chmod(0o755)
            env = {key: value for key, value in os.environ.items() if key != variable}
            env["PATH"] = f"{directory}:{env.get('PATH', '')}"
            script = str(ROOT / "scripts/seed-demo.sh")
            for args, tail in (([], "app.seed_demo"), (["--reset"], "app.seed_demo --reset")):
                log.write_text("")
                result = subprocess.run([script, *args], cwd=directory, env=env,
                                        text=True, capture_output=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                call, inherited = log.read_text().strip().split("|")
                self.assertEqual(
                    call, f"compose exec -T -e {variable}=true backend python -m {tail}")
                self.assertEqual(inherited, "unset")
            log.write_text("")
            result = subprocess.run([script, "--unknown"], cwd=directory, env=env,
                                    text=True, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(log.read_text(), "")

    def test_readme_documents_the_seed_script_and_credentials(self):
        readme = (ROOT / "README.md").read_text()
        for text in ("scripts/seed-demo.sh", "--reset", "demo@demo.fitos.local", "FitOS-Demo-2026!"):
            self.assertIn(text, readme)
        self.assertGreaterEqual(len("FitOS-Demo-2026!"), 12)


    def test_off_base_url_reaches_only_the_backend_with_the_real_default(self):
        name = "FITOS_OFF_BASE_URL"
        real = "https://world.openfoodfacts.org"
        with tempfile.TemporaryDirectory() as directory:
            empty_file = Path(directory) / "empty.env"
            custom_file = Path(directory) / "custom.env"
            empty_file.write_text("")
            custom_file.write_text(f"{name}=http://off-fake:9000\n")
            for env_file, expected in ((empty_file, real), (custom_file, "http://off-fake:9000")):
                services = compose_config(env_file)["services"]
                self.assertEqual(as_mapping(services["backend"].get("environment")).get(name), expected)
                for service_name, service in services.items():
                    if service_name != "backend":
                        self.assertNotIn(name, as_mapping(service.get("environment")), service_name)

    def test_env_example_documents_the_off_base_url(self):
        assignments = dict(
            line.split("=", 1) for line in (ROOT / ".env.example").read_text().splitlines()
            if line.strip() and not line.startswith("#"))
        self.assertEqual(assignments.get("FITOS_OFF_BASE_URL"), "https://world.openfoodfacts.org")

    def test_readme_documents_https_and_the_off_base_url(self):
        readme = (ROOT / "README.md").read_text()
        for text in ("FITOS_OFF_BASE_URL", "https://world.openfoodfacts.org", "mkcert",
                     "HTTPS", "localhost", "secure context", "manually always works"):
            self.assertIn(text, readme)


    def test_community_settings_reach_only_the_backend_with_their_defaults(self):
        defaults = {"FITOS_OPERATOR_EMAIL": "operator@fitos.local",
                    "FITOS_PUBLIC_PROFILE_ENABLED": "false"}
        custom = {"FITOS_OPERATOR_EMAIL": "ops@example.test",
                  "FITOS_PUBLIC_PROFILE_ENABLED": "true"}
        with tempfile.TemporaryDirectory() as directory:
            empty_file = Path(directory) / "empty.env"
            custom_file = Path(directory) / "custom.env"
            empty_file.write_text("")
            custom_file.write_text("".join(f"{k}={v}\n" for k, v in custom.items()))
            for env_file, expected in ((empty_file, defaults), (custom_file, custom)):
                services = compose_config(env_file)["services"]
                backend_env = as_mapping(services["backend"].get("environment"))
                for name, value in expected.items():
                    self.assertEqual(backend_env.get(name), value)
                for service_name, service in services.items():
                    if service_name == "backend":
                        continue
                    build = service.get("build")
                    build_args = as_mapping(build.get("args")) if isinstance(build, dict) else {}
                    for name in expected:
                        self.assertNotIn(name, as_mapping(service.get("environment")), service_name)
                        self.assertNotIn(name, build_args, service_name)

    def test_env_example_documents_the_community_settings(self):
        assignments = dict(
            line.split("=", 1) for line in (ROOT / ".env.example").read_text().splitlines()
            if line.strip() and not line.startswith("#"))
        self.assertEqual(assignments.get("FITOS_OPERATOR_EMAIL"), "operator@fitos.local")
        self.assertEqual(assignments.get("FITOS_PUBLIC_PROFILE_ENABLED"), "false")

    def test_readme_documents_the_community_settings(self):
        readme = (ROOT / "README.md").read_text()
        for text in ("FITOS_OPERATOR_EMAIL", "operator@fitos.local", "Mailpit",
                     "FITOS_PUBLIC_PROFILE_ENABLED", "`false` by default"):
            self.assertIn(text, readme)

    def test_professional_flag_reaches_backend_and_web_with_its_default(self):
        name = "FITOS_PROFESSIONAL_ENABLED"
        with tempfile.TemporaryDirectory() as directory:
            empty_file = Path(directory) / "empty.env"
            custom_file = Path(directory) / "custom.env"
            empty_file.write_text("")
            custom_file.write_text(f"{name}=true\n")
            for env_file, expected in ((empty_file, "false"), (custom_file, "true")):
                services = compose_config(env_file)["services"]
                for service_name in ("backend", "frontend"):
                    environment = as_mapping(services[service_name].get("environment"))
                    self.assertEqual(environment.get(name), expected, service_name)
                for service_name, service in services.items():
                    if service_name in ("backend", "frontend"):
                        continue
                    build = service.get("build")
                    build_args = as_mapping(build.get("args")) if isinstance(build, dict) else {}
                    self.assertNotIn(name, as_mapping(service.get("environment")), service_name)
                    self.assertNotIn(name, build_args, service_name)

    def test_env_example_documents_the_professional_flag(self):
        assignments = dict(
            line.split("=", 1) for line in (ROOT / ".env.example").read_text().splitlines()
            if line.strip() and not line.startswith("#"))
        self.assertEqual(assignments.get("FITOS_PROFESSIONAL_ENABLED"), "false")

    def test_readme_documents_the_professional_flag(self):
        readme = " ".join((ROOT / "README.md").read_text().split())
        for text in ("FITOS_PROFESSIONAL_ENABLED", "backend and the web", "`false` by default"):
            self.assertIn(text, readme)

    def test_allowed_origins_reach_only_the_backend_with_the_local_default(self):
        name = "FITOS_ALLOWED_ORIGINS"
        local = "http://localhost:8080,http://127.0.0.1:8080"
        custom = f"{local},https://192.168.1.20:8443"
        with tempfile.TemporaryDirectory() as directory:
            empty_file = Path(directory) / "empty.env"
            custom_file = Path(directory) / "custom.env"
            empty_file.write_text("")
            custom_file.write_text(f"{name}={custom}\n")
            for env_file, expected in ((empty_file, local), (custom_file, custom)):
                services = compose_config(env_file)["services"]
                self.assertEqual(as_mapping(services["backend"].get("environment")).get(name), expected)
                for service_name, service in services.items():
                    if service_name == "backend":
                        continue
                    build = service.get("build")
                    build_args = as_mapping(build.get("args")) if isinstance(build, dict) else {}
                    self.assertNotIn(name, as_mapping(service.get("environment")), service_name)
                    self.assertNotIn(name, build_args, service_name)

    def test_env_example_documents_the_allowed_origins(self):
        text = (ROOT / ".env.example").read_text()
        assignments = dict(
            line.split("=", 1) for line in text.splitlines()
            if line.strip() and not line.startswith("#"))
        self.assertEqual(assignments.get("FITOS_ALLOWED_ORIGINS"),
                         "http://localhost:8080,http://127.0.0.1:8080")
        self.assertIn("# FITOS_ALLOWED_ORIGINS=http://localhost:8080,http://127.0.0.1:8080,https://", text)

    def test_readme_documents_the_allowed_origins_and_the_demo_reset(self):
        readme = " ".join((ROOT / "README.md").read_text().split())
        for text in ("FITOS_ALLOWED_ORIGINS", "http://localhost:8080,http://127.0.0.1:8080",
                     "FITOS_ALLOWED_ORIGINS=http://localhost:8080,http://127.0.0.1:8080,https://",
                     "HTTPS", "replaces the default", "FITOS_PORT",
                     "./scripts/seed-demo.sh --reset` before each manual delivery check"):
            self.assertIn(text, readme)


    def test_caddy_serves_the_error_page_for_502_and_503_outside_the_api(self):
        """SYS-008: Caddy serves the error page for 502 and 503 outside /api."""
        site = caddy_site()
        self.assertEqual(len(children(site, "handle_errors")), 1)
        errors, handle = error_page_route(site)
        self.assertEqual(errors["tokens"][1:], ["502", "503"])
        matchers = {child["tokens"][0]: child["tokens"][1:] for child in errors["children"]
                    if child["tokens"][0].startswith("@")}
        self.assertEqual(len(errors["children"]), len(matchers) + 1, "only matchers and one handle")
        self.assertEqual(len(handle["tokens"]), 2)
        self.assertEqual(matchers.get(handle["tokens"][1]), ["not", "path", "/api/*"])
        directives = [child["tokens"] for child in handle["children"] if not child["children"]]
        self.assertIn(["root", "*", "/srv/errors"], directives)
        self.assertIn(["rewrite", "*", "/proxy-error.html"], directives)
        self.assertIn(["header", "Cache-Control", "no-store"], directives)
        self.assertIn(["templates"], directives)
        (file_server,) = children(handle, "file_server")
        self.assertEqual([child["tokens"] for child in file_server["children"]],
                         [["status", "{err.status_code}"]])
        self.assertTrue((ERRORS_DIR / "proxy-error.html").is_file())

    def test_caddy_error_page_is_spanish_with_inline_styles_only(self):
        source = ERROR_PAGE.read_text(encoding="utf-8")
        page = PageReader()
        page.feed(source)
        page.close()
        self.assertEqual(page.elements[0]["tag"], "html")
        self.assertEqual(page.elements[0]["attrs"].get("lang"), "es")
        schemes = [meta["attrs"].get("content", "").split() for meta in page.find("meta")
                   if meta["attrs"].get("name") == "color-scheme"]
        self.assertEqual(schemes, [["light", "dark"]])
        self.assertEqual(page.text("title"), ["FitOS no responde ahora mismo"])
        self.assertEqual(page.text("h1"), ["FitOS no responde ahora mismo"])
        self.assertEqual(page.text("p"),
                         ["Puede que se esté actualizando. Espera un momento y vuelve a intentarlo."])
        links = page.find("a")
        self.assertEqual(page.text("a"), ["Volver a intentarlo"])
        self.assertEqual(links[0]["attrs"].get("href"), "")
        self.assertEqual(page.text("small"), ['Error {{placeholder "http.error.status_code"}}'])

        loading = {"script", "link", "img", "iframe", "object", "embed", "source", "video",
                   "audio", "picture", "svg", "base"}
        self.assertEqual([e["tag"] for e in page.elements if e["tag"] in loading], [])
        for element in page.elements:
            self.assertFalse({"src", "srcset", "data", "poster"} & set(element["attrs"]), element["tag"])
        lowered = source.lower()
        for text in ("url(", "@import", "@font-face", "http://", "https://", "//fonts."):
            self.assertNotIn(text, lowered)

        self.assertEqual(len(page.find("style")), 1)
        css = re.sub(r"\s+", "", page.find("style")[0]["text"]).upper()
        light, separator, dark = css.partition("@MEDIA(PREFERS-COLOR-SCHEME:DARK)")
        self.assertEqual(separator, "@MEDIA(PREFERS-COLOR-SCHEME:DARK)")
        for value in ("#C8AC86", "#241809", "#44603D", "#F1EBDD", "#2F4A2B"):
            self.assertIn(value, light)
        for value in ("#262723", "#F0EADC", "#8DB087", "#16200F", "#A9CCA3"):
            self.assertIn(value, dark)

    def test_compose_mounts_the_error_page_in_caddy(self):
        _, handle = error_page_route(caddy_site())
        (root,) = [child["tokens"][-1] for child in handle["children"] if child["tokens"][0] == "root"]
        with tempfile.TemporaryDirectory() as directory:
            empty_file = Path(directory) / "empty.env"
            empty_file.write_text("")
            volumes = compose_config(empty_file)["services"]["caddy"]["volumes"]
        binds = {volume["target"]: volume for volume in volumes if volume.get("type") == "bind"}
        for target, source in ((root, ERRORS_DIR), ("/etc/caddy/Caddyfile", CADDYFILE)):
            self.assertIn(target, binds)
            self.assertEqual(Path(binds[target]["source"]).resolve(), source.resolve())
            self.assertIs(binds[target].get("read_only"), True, target)

    def test_caddy_keeps_proxying_the_root_and_the_api(self):
        """SYS-009: Caddy keeps proxying the root and the API."""
        site = caddy_site()
        self.assertEqual(sorted(child["tokens"][0] for child in site["children"]),
                         ["encode", "handle", "handle", "handle_errors"])
        routes = {tuple(handle["tokens"][1:]): [child["tokens"] for child in handle["children"]]
                  for handle in children(site, "handle")}
        self.assertEqual(routes, {("/api/*",): [["reverse_proxy", "backend:8000"]],
                                  (): [["reverse_proxy", "frontend:3000"]]})
        errors, _ = error_page_route(site)
        self.assertTrue(errors["tokens"][1:])
        self.assertFalse([code for code in errors["tokens"][1:] if not code.startswith("5")])
        with tempfile.TemporaryDirectory() as directory:
            empty_file = Path(directory) / "empty.env"
            empty_file.write_text("")
            services = compose_config(empty_file)["services"]
        self.assertIn("http://127.0.0.1:3000", " ".join(services["frontend"]["healthcheck"]["test"]))
        self.assertIn("http://127.0.0.1/api/health", services["caddy"]["healthcheck"]["test"])


suite = unittest.defaultTestLoader.loadTestsFromTestCase(AiEnvironmentTests)
tests = list(suite)
result = unittest.TestResult()
suite.run(result)
root = ET.Element("testsuite", name="scripts.test_ai_env", tests=str(result.testsRun),
                  failures=str(len(result.failures)), errors=str(len(result.errors)))
problems = {test.id(): ("failure", detail) for test, detail in result.failures}
problems.update({test.id(): ("error", detail) for test, detail in result.errors})
for test in tests:
    case = ET.SubElement(root, "testcase", classname="scripts.test_ai_env",
                         name=test._testMethodName)
    if test.id() in problems:
        kind, detail = problems[test.id()]
        ET.SubElement(case, kind, message=detail.splitlines()[-1]).text = detail
ET.ElementTree(root).write(ROOT / "artifacts/infra-tests.xml", encoding="utf-8", xml_declaration=True)
for test, detail in result.failures + result.errors:
    print(f"FAIL {test._testMethodName}: {detail.splitlines()[-1]}")
print(f"{result.testsRun} tests, {len(result.failures) + len(result.errors)} failures")
raise SystemExit(0 if result.wasSuccessful() else 1)
PY
