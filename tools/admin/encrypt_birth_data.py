"""One-off: encrypt birth details saved before Phase 9.

    $env:BIRTH_DATA_KEY = "<the same key as the Cloud Functions secret>"
    python tools/admin/encrypt_birth_data.py --project starlit-dev            # dry run: counts only
    python tools/admin/encrypt_birth_data.py --project starlit-dev --apply

Finds every users/{uid}/private/birth still in plain text and replaces it with
the encrypted form (safety/crypto.py). Safe to run twice.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "functions"))

from safety.crypto import is_sealed, load_key, seal  # noqa: E402


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--project", required=True)
    ap.add_argument("--apply", action="store_true")
    args = ap.parse_args()
    key = load_key()

    import firebase_admin
    from firebase_admin import firestore

    firebase_admin.initialize_app(options={"projectId": args.project})
    db = firestore.client()
    plain = done = 0
    for snap in db.collection_group("private").stream():
        if snap.id != "birth":
            continue
        data = snap.to_dict() or {}
        if is_sealed(data):
            continue
        plain += 1
        if args.apply:
            uid = snap.reference.parent.parent.id
            birth = {k: v for k, v in data.items() if k != "updatedAt"}
            snap.reference.set({**seal(birth, key, uid), "updatedAt": firestore.SERVER_TIMESTAMP})
            done += 1
    print(f"{plain} plain-text birth docs found; {done} encrypted." + ("" if args.apply else " (dry run: add --apply)"))


if __name__ == "__main__":
    main()
