"""Phase 10: beta feedback and client error reports."""
import sys
from datetime import datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from fakes import InMemoryStore  # noqa: E402
from matching import MatchingError  # noqa: E402
from ops.feedback import MAX_FEEDBACK_PER_DAY, fingerprint, handle_report_error, handle_send_feedback  # noqa: E402

NOW = datetime(2026, 12, 9, 15, 0, tzinfo=ZoneInfo("Asia/Kolkata"))


@pytest.fixture
def store():
    s = InMemoryStore()
    s.add_user("asha", gender="woman", wants=["men"], age=27, moon_longitude=113.59)
    return s


def test_feedback_is_saved_with_who_and_which_build(store):
    handle_send_feedback(store, "asha", {"text": " Love the Day Out map! ", "kind": "love", "screen": "day_out",
                                         "appBuild": 10, "platform": "android"}, NOW)
    f = store.app_feedback[0]
    assert (f["uid"], f["kind"], f["text"], f["appBuild"], f["status"]) == ("asha", "love", "Love the Day Out map!", 10, "new")
    handle_send_feedback(store, "asha", {"text": "x", "kind": "rant", "appBuild": 10, "platform": "nokia"}, NOW)
    assert (store.app_feedback[1]["kind"], store.app_feedback[1]["platform"]) == ("other", "other")


@pytest.mark.parametrize("data", [None, {}, {"text": "  ", "appBuild": 1}, {"text": "x" * 2001, "appBuild": 1},
                                  {"text": "hi"}, {"text": "hi", "appBuild": "10"}])
def test_feedback_checks(store, data):
    with pytest.raises(MatchingError):
        handle_send_feedback(store, "asha", data, NOW)


def test_feedback_daily_limit(store):
    for _ in range(MAX_FEEDBACK_PER_DAY):
        handle_send_feedback(store, "asha", {"text": "bug", "appBuild": 10}, NOW)
    with pytest.raises(MatchingError) as e:
        handle_send_feedback(store, "asha", {"text": "one more", "appBuild": 10}, NOW)
    assert e.value.code == "resource-exhausted"
    handle_send_feedback(store, "asha", {"text": "next day", "appBuild": 10}, NOW + timedelta(days=1, minutes=1))


def test_errors_group_by_fingerprint(store):
    stack = "#0      ChatScreen.build (package:starlit/chat_screen.dart:120:7)\n#1      StatelessElement.build"
    other_line = stack.replace(":120:7", ":131:9")
    assert fingerprint("RangeError (index): Invalid value: 5", stack) == fingerprint("RangeError (index): Invalid value: 9", other_line)
    assert fingerprint("Null check operator", stack) != fingerprint("RangeError", stack)

    for build, platform in [(10, "android"), (10, "ios"), (11, "android")]:
        out = handle_report_error(store, None, {"message": "Null check operator used on a null value", "stack": stack,
                                                "fatal": True, "appBuild": build, "platform": platform}, NOW)
    e = store.client_errors[out["id"]]
    assert e["count"] == 3 and e["builds"] == {10, 11} and e["platforms"] == {"android", "ios"} and e["fatal"]
    with pytest.raises(MatchingError):
        handle_report_error(store, "asha", {"message": "", "appBuild": 10}, NOW)
