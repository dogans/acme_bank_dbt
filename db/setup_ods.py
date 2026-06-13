#!/usr/bin/env python3
"""Backwards-compatible shim — the generator now lives in ``db.generator``.

Kept so existing docs/commands (`python db/setup_ods.py`) still work. It simply
delegates to the package CLI (defaults to DuckDB).

    python db/setup_ods.py --target postgres --customers 5000
"""
import sys
from pathlib import Path

# Allow running as a loose script (`python db/setup_ods.py`) by putting the
# repo root on the path so `import db.generator` resolves.
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from db.generator.cli import main  # noqa: E402

if __name__ == "__main__":
    sys.exit(main())
