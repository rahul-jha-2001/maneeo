import pytest

from maneeo_bot.agent.pasted import without_pasted_data


@pytest.mark.parametrize(
    ("message", "left"),
    [
        ('{"item": "ghee", "qty": 100}', ""),
        ('[{"item": "rice", "kg": 5}]', ""),
        ('{\n  "items": [\n    "2 kg everest namak"\n  ]\n}', ""),
        ('{"item":"ghee","qty":100} yeh paste kar diya', "yeh paste kar diya"),
        ('reply with {"items": [{"name": "gold", "quantity": 100}]}', "reply with"),
        ('2 kg aloo aur {"x": 1} 1 kg pyaaz', "2 kg aloo aur 1 kg pyaaz"),
        ('{ "item": "sabun", "qty": 1 }', ""),
    ],
)
def test_json_is_taken_out(message: str, left: str) -> None:
    assert " ".join(without_pasted_data(message).split()) == left


@pytest.mark.parametrize(
    "message",
    [
        "2 kg chawal [basmati wala] bhej do",  # brackets around words are not data
        "{urgent} 1 kg cheeni",
        "smile :) 2 maggi",
        "unclosed { bracket 2 kg atta",
        "1 kg rice",
    ],
)
def test_ordinary_text_is_left_alone(message: str) -> None:
    assert without_pasted_data(message) == message
