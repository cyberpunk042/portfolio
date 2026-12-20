"""Redaction of sampled production traces, before they are written.

A trace holds what a customer typed and what the assistant answered. Before
one leaves the process it is redacted here, so the raw text never reaches
Log Analytics. Replaced:

    e-mail addresses         [EMAIL]   (except @ledgerly.example, the
                                        support addresses the answers quote)
    IBANs                    [IBAN]
    runs of 9+ digits, with  [NUMBER]  card, account, phone and tax numbers
      spaces, dots or dashes

This removes the identifiers that are easy to recognise. It does NOT find
names, street addresses or free-text descriptions of a person: that is why
traces are also sampled, kept for a limited time and reviewed by a person
before any of them becomes a dataset row (README §3.6).
"""

from __future__ import annotations

import re

_EMAIL = re.compile(r"\b[A-Za-z0-9._%+-]+@([A-Za-z0-9-]+\.)+[A-Za-z]{2,}\b")
_IBAN = re.compile(r"\b[A-Z]{2}\d{2}(?:[ ]?[A-Z0-9]{4}){2,7}(?:[ ]?[A-Z0-9]{1,4})?\b")
# 9 or more digits, possibly grouped by single spaces, dots or dashes. Shorter
# numbers (prices, dates, "15 users") stay readable.
_NUMBER = re.compile(r"(?<![\w.])\+?\d(?:[ .-]?\d){8,}(?![\w])")
_KEEP_DOMAIN = "@ledgerly.example"


def redact(text: str) -> str:
    def email(match: re.Match[str]) -> str:
        value = match.group(0)
        return value if value.lower().endswith(_KEEP_DOMAIN) else "[EMAIL]"

    text = _EMAIL.sub(email, text)
    text = _IBAN.sub("[IBAN]", text)
    return _NUMBER.sub("[NUMBER]", text)
