import unittest
from datetime import date

from policy import evaluate

TODAY = date(2026, 12, 28)


def finding(severity="High", state="fixed", vid="CVE-TEST-1"):
    return {
        "vulnerability": {"id": vid, "severity": severity, "fix": {"state": state}},
        "artifact": {"name": "demo", "version": "1.0"},
    }


def run(matches=(), exceptions=None, sig=True, att=True):
    return evaluate(sig, att, list(matches), exceptions, TODAY)


class PolicyTest(unittest.TestCase):
    def test_clean_image_is_allowed(self):
        self.assertTrue(run()["allowed"])

    def test_unsigned_image_is_denied(self):
        self.assertFalse(run(sig=False)["allowed"])

    def test_missing_attestation_is_denied(self):
        self.assertFalse(run(att=False)["allowed"])

    def test_fixable_high_is_denied(self):
        self.assertFalse(run([finding()])["allowed"])

    def test_unfixed_critical_is_reported_not_blocked(self):
        result = run([finding("Critical", "not-fixed")])
        self.assertTrue(result["allowed"])
        self.assertEqual(result["unfixed_high_critical"], 1)

    def test_medium_is_ignored(self):
        self.assertTrue(run([finding("Medium")])["allowed"])

    def test_valid_exception_allows(self):
        self.assertTrue(run([finding()], {"CVE-TEST-1": date(2027, 1, 5)})["allowed"])

    def test_expired_exception_denies(self):
        self.assertFalse(run([finding()], {"CVE-TEST-1": date(2026, 12, 1)})["allowed"])


if __name__ == "__main__":
    unittest.main()
