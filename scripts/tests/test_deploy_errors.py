"""Offline EasyCLI error propagation checks; no registry, WFM or device access."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]


class DeploymentErrors(unittest.TestCase):
    def run_case(self, interactive, mode):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            mock = root / 'maestro'
            mock.write_text('''#!/bin/bash
case " $* " in
 *" apply "*)
  case "$TEST_MODE" in
   zero-error) echo 'failed to process deployment profiles: servicePort is not declared'; exit 0 ;;
   nonzero) echo 'request rejected' >&2; exit 7 ;;
   success) echo 'accepted'; exit 0 ;;
  esac ;;
 *" list app-pkg "*) echo '{"Data":[{"items":[{"id":"package-id","metadata":{"name":"fixture"}}]}]}' ;;
 *" list deployment "*) echo listed >> "$TEST_TMP/listed" ;;
esac
''')
            mock.chmod(0o700)
            script = '''set -e
source "$TEST_SOURCE"
check_maestro_cli() { return 0; }
generate_instance_yaml_from_oci() { echo 'fixture: true' > "$4"; }
calculate_checksum() { echo fixture; }
verify_file_integrity() { return 0; }
mktemp() { command mktemp "$TEST_TMP/input.XXXXXX"; }
'''
            script += 'deploy_instance' if interactive else 'deploy_instance_non_interactive package-id target-id'
            result = subprocess.run(['bash', '-c', script], input='package-id\ntarget-id\n\n', text=True,
                                    capture_output=True, timeout=10,
                                    env=dict(os.environ, TEST_TMP=tmp, TEST_MODE=mode,
                                             MAESTRO_CLI_PATH=tmp, EXPOSED_SYMPHONY_HOST='unused.invalid',
                                             EXPOSED_SYMPHONY_PORT='0',
                                             TEST_SOURCE=os.environ.get('CLI_INSTANCES_SOURCE', str(ROOT / 'scripts/easy-cli/cli-instances.sh'))))
            output = result.stdout + result.stderr
            if mode == 'success':
                self.assertEqual(result.returncode, 0, output)
                self.assertIn('Instance deployment request sent successfully!', output)
                self.assertTrue((root / 'listed').exists())
            else:
                self.assertNotEqual(result.returncode, 0, output)
                self.assertNotIn('Instance deployment request sent successfully!', output)
                self.assertFalse((root / 'listed').exists(), output)
            self.assertEqual(list(root.glob('input.*')), [], output)

    def test_generator_does_not_invent_port_override(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            descriptor = root / 'margo.yaml'
            descriptor.write_text("""id: io.example.fixture
metadata:
  name: Fixture
deploymentProfiles:
  - key: margo.org/deployment/compose
    components:
      - name: fixture
        properties:
          repository: registry.example/fixture
          revision: 1.0.0
""")
            output = root / 'instance.yaml'
            result = subprocess.run(['bash', '-c',
                                     'source "$1"; generate_instance fixture package-id target-id registry.example/fixture "$2" "$3" margo.org/deployment/compose',
                                     'fixture', str(ROOT / 'scripts/easy-cli/cli-yaml-gen.sh'),
                                     str(output), str(descriptor)], capture_output=True, text=True, timeout=10)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            text = output.read_text()
            self.assertIn('margo.org/deployment/compose', text)
            self.assertIn('name: fixture', text)
            self.assertNotIn('servicePort', text)
            self.assertNotIn('PORTS.', text)

    def test_non_interactive_zero_exit_error(self):
        self.run_case(False, 'zero-error')

    def test_non_interactive_nonzero_exit(self):
        self.run_case(False, 'nonzero')

    def test_non_interactive_success(self):
        self.run_case(False, 'success')

    def test_interactive_zero_exit_error(self):
        self.run_case(True, 'zero-error')

    def test_interactive_nonzero_exit(self):
        self.run_case(True, 'nonzero')

    def test_interactive_success(self):
        self.run_case(True, 'success')


if __name__ == '__main__':
    unittest.main()
