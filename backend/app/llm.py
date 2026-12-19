"""One entry point for every AI feature: `ask_llm()`.

It tries the free Google Gemini API first, then the free Groq API. Gemini can also read
images and PDFs; Groq is text only, so requests with a file go to Gemini alone.

Privacy: Gemini's free tier may use prompts to improve Google's products. Callers must
never put names, phone numbers or addresses in a prompt: send only age, sex, conditions,
test values and similar.

Check your keys from the backend folder:
    .venv\\Scripts\\python -m app.llm "Suggest a healthy South Indian breakfast"
"""
from __future__ import annotations

import json
import logging
import os
import sys
from dataclasses import dataclass

log = logging.getLogger(__name__)

# Fast and accurate on lab reports in our tests (Dec 2026); the free key lists the models it can use.
DEFAULT_GEMINI_MODEL = "gemini-3.5-flash-lite"


class LLMUnavailable(RuntimeError):
    """Every configured provider failed or none is configured."""


@dataclass
class LLMRequest:
    prompt: str
    system: str | None = None
    json_output: bool = False
    file_bytes: bytes | None = None  # an image or PDF for the model to read
    file_mime: str | None = None     # e.g. "image/jpeg", "application/pdf"
    temperature: float = 0.4


@dataclass
class LLMResult:
    text: str
    provider: str

    def json(self):
        """Parse the reply as JSON (tolerates a ```json fence around it)."""
        text = self.text.strip()
        if text.startswith("```"):
            text = text.strip("`")
            text = text[text.find("\n") + 1:] if "\n" in text else text
            text = text.removesuffix("```").strip()
        return json.loads(text)


def _settings(name: str) -> str:
    try:
        from flask import current_app
        return current_app.config.get(name, "") or ""
    except RuntimeError:  # called outside a Flask app (CLI)
        from .config import Config
        return getattr(Config, name, "") or os.getenv(name, "")


def _gemini(req: LLMRequest) -> str:
    """Tries GEMINI_MODEL, then GEMINI_FALLBACK_MODEL (a busy model returns 503 for a while)."""
    key = _settings("GEMINI_API_KEY")
    if not key:
        raise LLMUnavailable("GEMINI_API_KEY not set")
    from google import genai
    from google.genai import types

    client = genai.Client(api_key=key)
    contents: list = []
    if req.file_bytes:
        contents.append(types.Part.from_bytes(data=req.file_bytes, mime_type=req.file_mime or "image/jpeg"))
    contents.append(req.prompt)
    config = types.GenerateContentConfig(
        system_instruction=req.system,
        temperature=req.temperature,
        response_mime_type="application/json" if req.json_output else None,
    )
    models = [m for m in (_settings("GEMINI_MODEL") or DEFAULT_GEMINI_MODEL, _settings("GEMINI_FALLBACK_MODEL")) if m]
    errors = []
    for model in dict.fromkeys(models):  # keeps order, drops a repeat
        try:
            response = client.models.generate_content(model=model, contents=contents, config=config)
        except Exception as exc:
            log.warning("Gemini model %s failed: %s", model, exc)
            errors.append(f"{model}: {exc}")
            continue
        if response.text:
            return response.text
        errors.append(f"{model}: empty reply")
    raise LLMUnavailable("; ".join(errors))


def _groq(req: LLMRequest) -> str:
    key = _settings("GROQ_API_KEY")
    if not key:
        raise LLMUnavailable("GROQ_API_KEY not set")
    if req.file_bytes:
        raise LLMUnavailable("Groq fallback is text only")
    from groq import Groq

    messages = []
    if req.system:
        messages.append({"role": "system", "content": req.system})
    messages.append({"role": "user", "content": req.prompt})
    kwargs = {}
    if req.json_output:
        kwargs["response_format"] = {"type": "json_object"}
    response = Groq(api_key=key).chat.completions.create(
        model=_settings("GROQ_MODEL") or "openai/gpt-oss-120b",
        messages=messages,
        temperature=req.temperature,
        **kwargs,
    )
    text = response.choices[0].message.content
    if not text:
        raise LLMUnavailable("Groq returned an empty reply")
    return text


PROVIDERS = [("gemini", _gemini), ("groq", _groq)]


def ask_llm(prompt: str, *, system: str | None = None, json_output: bool = False,
            file_bytes: bytes | None = None, file_mime: str | None = None,
            temperature: float = 0.4) -> LLMResult:
    """Ask the first provider that works. Raises LLMUnavailable if all fail."""
    req = LLMRequest(prompt, system, json_output, file_bytes, file_mime, temperature)
    errors = []
    for name, call in PROVIDERS:
        try:
            return LLMResult(text=call(req), provider=name)
        except Exception as exc:  # rate limit, network, bad key, missing key...
            log.warning("LLM provider %s failed: %s", name, exc)
            errors.append(f"{name}: {exc}")
    raise LLMUnavailable("; ".join(errors))


if __name__ == "__main__":
    question = " ".join(sys.argv[1:]) or "Say hello in one short sentence."
    try:
        result = ask_llm(question)
    except LLMUnavailable as exc:
        print(f"No AI provider worked: {exc}")
        sys.exit(1)
    print(f"[{result.provider}] {result.text}")
