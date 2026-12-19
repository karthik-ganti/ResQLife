"""Food allergy check for meal plans, applied on the server to every plan (AI or built-in).

Each allergy the user wrote in their profile becomes a set of words to look for: its
common English, Indian-English, Telugu and Hindi names. An allergy we have no list for is
matched by the word itself. English words match whole words only ("egg" does not match
"eggplant"); Telugu and Hindi words match anywhere in the text.
"""
from __future__ import annotations

import re

# group -> (words that name this allergy in a profile, words that reveal it in a meal)
ALLERGEN_GROUPS: dict[str, tuple[set[str], set[str]]] = {
    "peanut": ({"peanut", "peanuts", "groundnut", "groundnuts"},
               {"peanut", "peanuts", "groundnut", "groundnuts", "moongphali", "mungfali", "palli", "pallilu",
                "verusenaga", "chikki", "వేరుశనగ", "వేరుశెనగ", "పల్లీ", "పల్లి", "मूंगफली"}),
    "milk": ({"milk", "dairy", "lactose", "milk products"},
             {"milk", "curd", "curds", "yogurt", "yoghurt", "dahi", "buttermilk", "chaas", "lassi", "majjiga",
              "perugu", "paneer", "cheese", "ghee", "butter", "cream", "khoa", "khoya", "raita", "kheer",
              "payasam", "పాలు", "పెరుగు", "మజ్జిగ", "నెయ్యి", "పనీర్", "दूध", "दही", "छाछ", "पनीर", "घी",
              "मक्खन", "रायता", "लस्सी"}),
    "egg": ({"egg", "eggs"},
            {"egg", "eggs", "omelette", "omelet", "anda", "guddu", "గుడ్డు", "గుడ్లు", "ఆమ్లెట్", "अंडा", "अंडे",
             "ऑमलेट"}),
    "gluten": ({"gluten", "wheat", "celiac", "coeliac"},
               {"wheat", "atta", "maida", "roti", "rotis", "chapati", "chapatis", "chapathi", "phulka", "phulkas",
                "paratha", "parathas", "puri", "poori", "bread", "toast", "rava", "suji", "sooji", "semolina",
                "upma", "dalia", "samosa", "naan", "barley", "గోధుమ", "చపాతీ", "రొట్టె", "ఉప్మా", "రవ్వ",
                "गेहूं", "गेहूँ", "रोटी", "चपाती", "पराठा", "सूजी", "मैदा"}),
    "fish": ({"fish", "seafood", "shellfish", "prawn", "prawns", "shrimp"},
             {"fish", "prawn", "prawns", "shrimp", "crab", "seafood", "chepa", "royyalu", "చేప", "చేపలు", "రొయ్య",
              "मछली", "झींगा"}),
    "soy": ({"soy", "soya", "soybean", "soybeans"},
            {"soy", "soya", "soybean", "soybeans", "tofu", "సోయా", "सोया"}),
    "tree_nut": ({"nut", "nuts", "tree nut", "tree nuts", "almond", "almonds", "cashew", "cashews", "walnut"},
                 {"almond", "almonds", "badam", "cashew", "cashews", "kaju", "walnut", "walnuts", "pista",
                  "pistachio", "బాదం", "జీడిపప్పు", "బాదాం", "बादाम", "काजू", "अखरोट"}),
    "sesame": ({"sesame", "til", "gingelly"},
               {"sesame", "til", "gingelly", "nuvvulu", "నువ్వులు", "నువ్వు", "तिल"}),
}

_LATIN = re.compile(r"^[a-z][a-z ]*$")


def _norm(word: str) -> str:
    return " ".join(str(word).lower().split())


def allergen_words(allergies: list[str] | None) -> dict[str, set[str]]:
    """{label shown to the user: words to look for}. Ignores empty entries."""
    out: dict[str, set[str]] = {}
    for raw in allergies or []:
        a = _norm(raw)
        if not a:
            continue
        for group, (names, words) in ALLERGEN_GROUPS.items():
            if a in names or a.rstrip("s") in names:
                out.setdefault(group, set()).update(words)
                break
        else:
            out.setdefault(a, set()).update({a, a.rstrip("s")} if len(a) > 3 else {a})
    return out


def _matches(text: str, word: str) -> bool:
    if _LATIN.match(word):
        return re.search(rf"(?<![a-z]){re.escape(word)}(?![a-z])", text) is not None
    return word in text


def found_allergens(text: str, words: dict[str, set[str]]) -> list[str]:
    """Which allergy labels appear in [text]."""
    t = _norm(text)
    return [label for label, ws in words.items() if any(_matches(t, w) for w in ws)]


def meal_text(meal: dict) -> str:
    return " ".join([meal.get("items") or "", *[str(c) for c in meal.get("contains") or []]])


def checked_labels(allergies: list[str] | None) -> list[str]:
    """Sorted allergy labels, stored with a plan so a changed allergy list makes a new plan."""
    return sorted(allergen_words(allergies))
