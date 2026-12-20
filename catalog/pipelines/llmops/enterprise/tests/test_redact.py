import pytest

from assistant.redact import redact


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("mail me at jane.doe+x@example.co.uk", "mail me at [EMAIL]"),
        ("card 4111 1111 1111 1111 please", "card [NUMBER] please"),
        ("card 4111-1111-1111-1111", "card [NUMBER]"),
        ("call +1 514 555 0199", "call [NUMBER]"),
        ("SIN 123-456-789", "SIN [NUMBER]"),
        ("IBAN DE89 3704 0044 0532 0130 00", "IBAN [IBAN]"),
        ("IBAN GB29NWBK60161331926819", "IBAN [IBAN]"),
    ],
)
def test_identifiers_are_replaced(text, expected):
    assert redact(text) == expected


@pytest.mark.parametrize(
    "text",
    [
        "Pro costs 15 USD per month, or 150 USD per year.",
        "Contact support@ledgerly.example or security@ledgerly.example.",
        "Invoice INV-2024-0012 is due on 2026-12-31.",
        "Up to 200 line items and 5,000 invoices per export.",
        "The fee is 2.9 % plus 0.30 USD.",
    ],
)
def test_ordinary_text_and_ledgerly_addresses_are_kept(text):
    assert redact(text) == text
