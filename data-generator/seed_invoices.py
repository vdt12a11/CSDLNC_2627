#!/usr/bin/env python3
"""Backward-compatible entry point; use seed_invoice_backfill.py for new runs."""

from seed_invoice_backfill import main


if __name__ == "__main__":
    raise SystemExit(main())
