"""Regression checks for stable and prerelease GitHub notes."""

import unittest
from unittest.mock import patch

import generate_release_notes as notes


class ReleaseNotesTests(unittest.TestCase):
    def _generate(self, tag: str) -> str:
        with (
            patch.object(notes, "git", return_value="a" * 40 + "\tfeat: route destinations"),
            patch.object(notes, "previous_tag", return_value="v1.0.0"),
            patch.object(notes, "curated_changelog", return_value="### Added\n\n- Routing."),
        ):
            return notes.release_notes(tag, "example/netpilot")

    def test_stable_notes_are_not_test_notes(self):
        body = self._generate("v1.2.0")
        self.assertIn("NetPilot v1.2.0 release.", body)
        self.assertIn("## Release changelog", body)
        self.assertIn("No WFP driver or Test Mode is required.", body)
        self.assertNotIn("test build", body)
        self.assertNotIn("live routing and installer acceptance remain pending", body)

    def test_prerelease_notes_keep_live_acceptance_warning(self):
        body = self._generate("v1.2.0-test.1")
        self.assertIn("NetPilot v1.2.0-test.1 test build.", body)
        self.assertIn("Windows live routing and installer acceptance remain pending.", body)


if __name__ == "__main__":
    unittest.main()
