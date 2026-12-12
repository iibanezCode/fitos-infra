#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
mkdir -p artifacts

python3 -I - <<'PY'
import json
import os
from pathlib import Path
import re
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
