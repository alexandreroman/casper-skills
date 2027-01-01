import os, sys, unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, ROOT)

from hooks.lib.guidance import TEXT

class TestGuidance(unittest.TestCase):
    def test_mentions_the_notify_mechanism(self):
        self.assertIn("casper notify --message", TEXT)

    def test_says_the_notification_cannot_be_answered(self):
        # Agents put the question in the notification, where the user
        # cannot reply; the question belongs in the conversation.
        self.assertIn("I cannot reply to it", TEXT)
        self.assertIn("in the conversation", TEXT)

    def test_mentions_blocked_status(self):
        self.assertIn("casper status set blocked", TEXT)

    def test_is_agent_neutral(self):
        lowered = TEXT.lower()
        for banned in ("claude", "codex", "opencode", "taskcreate", "taskupdate"):
            self.assertNotIn(banned, lowered, f"guidance names a specific agent or tool: {banned}")

    def test_points_at_the_entry_skill(self):
        # The guidance is the deterministic half of the entry skill's trigger:
        # description matching is a bet, but this hook only runs when the
        # session really is in a Casper terminal.
        self.assertIn("Read the `casper` skill", TEXT)

    def test_offers_to_merge_and_close_when_the_work_is_done(self):
        # An agent rarely opens references/workspace.md at the end of its
        # work, so the offer has to be in the text every session sees, with
        # its limits: an offer only, and never in the primary workspace.
        text = " ".join(TEXT.split())
        self.assertIn('"merge and close the workspace"', text)
        # Codex once made it as a passing remark and ended the turn on `done`.
        self.assertIn("a question, not a passing remark, so notify me and set `blocked`", text)
        self.assertIn('replaces any plain "merge into main"', text)
        self.assertIn("Do nothing until I pick it", text)
        self.assertIn("references/workspace.md", text)
        self.assertIn("no such offer in the primary workspace", text)

    def test_ends_with_newline(self):
        self.assertTrue(TEXT.endswith("\n"))

if __name__ == "__main__":
    unittest.main()
