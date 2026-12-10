"""Phase 3: message side effects, match notifications, push delivery."""
import sys
from pathlib import Path
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parent))

import pytest  # noqa: E402

from fakes import FakeNotifier, InMemoryStore  # noqa: E402
from matching import FcmNotifier, handle_new_message, handle_new_pair, handle_swipe, preview  # noqa: E402


@pytest.fixture
def matched():
    """Arjun and Meera, matched (Meera's like completed it)."""
    s = InMemoryStore()
    s.add_user("arjun", gender="man", wants=["women"], age=27, moon_longitude=113.59)
    s.add_user("meera", gender="woman", wants=["men"], age=26, moon_longitude=108.46)
    handle_swipe(s, "arjun", "meera", "like")
    handle_swipe(s, "meera", "arjun", "like")
    return s


def test_new_pairs_are_ready_for_chat(matched):
    pair = matched.pairs["arjun_meera"]
    assert pair["completedBy"] == "meera"
    assert pair["unread"] == {"arjun": 0, "meera": 0}
    assert pair["readAt"] == {} and pair["lastMessage"] is None


def test_message_updates_summary_unread_and_pushes_to_the_other_person(matched):
    notifier = FakeNotifier()
    to = handle_new_message(matched, notifier, "arjun_meera", {"senderId": "arjun", "text": "Hey! Coffee or chai?"})
    assert to == "meera"
    pair = matched.pairs["arjun_meera"]
    assert pair["lastMessage"] == "Hey! Coffee or chai?"
    assert pair["lastSenderId"] == "arjun"
    assert pair["unread"] == {"arjun": 0, "meera": 1}
    assert notifier.sent == [{"uid": "meera", "title": "Arjun", "body": "Hey! Coffee or chai?",
                              "data": {"type": "message", "pairId": "arjun_meera"}}]

    handle_new_message(matched, notifier, "arjun_meera", {"senderId": "arjun", "text": "😊"})
    assert matched.pairs["arjun_meera"]["unread"]["meera"] == 2


def test_messages_from_outsiders_or_to_unknown_pairs_are_ignored(matched):
    notifier = FakeNotifier()
    assert handle_new_message(matched, notifier, "arjun_meera", {"senderId": "kabir", "text": "hi"}) is None
    assert handle_new_message(matched, notifier, "nope", {"senderId": "arjun", "text": "hi"}) is None
    assert notifier.sent == []
    assert matched.pairs["arjun_meera"]["lastMessage"] is None


def test_preview_is_single_line_and_short():
    assert preview("Hi\n\nthere   you") == "Hi there you"
    long = preview("x" * 200)
    assert len(long) == 80 and long.endswith("…")
    assert preview("") == ""


def test_match_push_goes_only_to_the_person_who_liked_first(matched):
    notifier = FakeNotifier()
    assert handle_new_pair(notifier, "arjun_meera", matched.pairs["arjun_meera"]) == "arjun"
    (sent,) = notifier.sent
    assert sent["uid"] == "arjun" and sent["title"] == "It's a match ✨"
    assert sent["body"].startswith("You and Meera both said yes · ") and sent["body"].endswith("% match")
    assert sent["data"] == {"type": "match", "pairId": "arjun_meera"}


def test_malformed_pair_sends_nothing():
    notifier = FakeNotifier()
    assert handle_new_pair(notifier, "x", {"users": ["a"], "completedBy": "a"}) is None
    assert notifier.sent == []


# ------------------------------------------------------------- FCM delivery
class _Doc:
    def __init__(self, data):
        self.data, self.updates = data, []
        self.exists = data is not None

    def get(self):
        return self

    def to_dict(self):
        return self.data

    def update(self, u):
        self.updates.append(u)


class _Db:
    def __init__(self, doc):
        self.doc = doc

    def document(self, path):
        assert path == "users/meera/private/fcm"
        return self.doc


class UnregisteredError(Exception):
    pass


def test_fcm_sends_to_every_device_and_prunes_dead_tokens(monkeypatch):
    from firebase_admin import messaging

    captured = {}

    def fake_send(msg):
        captured["msg"] = msg
        return SimpleNamespace(success_count=1, responses=[
            SimpleNamespace(success=True, exception=None),
            SimpleNamespace(success=False, exception=UnregisteredError()),
        ])

    monkeypatch.setattr(messaging, "send_each_for_multicast", fake_send)
    doc = _Doc({"tokens": ["phone", "old-tablet"]})
    reached = FcmNotifier(_Db(doc)).send("meera", "Arjun", "Hi", {"type": "message", "pairId": "arjun_meera"})

    assert reached == 1
    assert captured["msg"].tokens == ["phone", "old-tablet"]
    assert captured["msg"].data == {"type": "message", "pairId": "arjun_meera"}
    assert len(doc.updates) == 1 and "tokens" in doc.updates[0]


def test_fcm_without_tokens_sends_nothing(monkeypatch):
    from firebase_admin import messaging

    monkeypatch.setattr(messaging, "send_each_for_multicast", lambda m: pytest.fail("should not send"))
    assert FcmNotifier(_Db(_Doc(None))).send("meera", "t", "b", {}) == 0
