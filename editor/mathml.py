r"""A small, dependency-free TeX to MathML converter for display equations in stories (`$$ ... $$` on its own lines).

Supported: letters and numbers, + - = / ( ) [ ], \frac{a}{b}, x^{2} and x_{t} (one token or a {group}), \text{words}, \times, \cdot, \div, \pm,
\leq, \geq, \neq, \approx, \sum, \alpha \beta \gamma \delta \epsilon \lambda \mu \sigma \theta \pi, and the spacing commands \, and \;.
Anything else raises MathError, so a typo is reported where the story is previewed instead of printing raw TeX. Browsers render MathML natively; no script or font is loaded.
"""
import html
import re


class MathError(ValueError):
    pass


SYMBOLS = {r"\times": "×", r"\cdot": "⋅", r"\div": "÷", r"\pm": "±", r"\leq": "≤", r"\geq": "≥", r"\neq": "≠",
           r"\approx": "≈", r"\sum": "∑", r"\alpha": "α", r"\beta": "β", r"\gamma": "γ", r"\delta": "δ",
           r"\epsilon": "ε", r"\lambda": "λ", r"\mu": "μ", r"\sigma": "σ", r"\theta": "θ", r"\pi": "π"}
SPACES = {r"\,": "0.17em", r"\;": "0.28em"}
TOKEN = re.compile(r"\\text\{[^{}]*\}|\\[A-Za-z]+|\\[,;]|\d+(?:\.\d+)?|[A-Za-z]|[{}^_]|\S")


def _tokens(src: str) -> list:
    return TOKEN.findall(src)


class _Parser:
    def __init__(self, src: str):
        self.t = _tokens(src); self.i = 0

    def peek(self):
        return self.t[self.i] if self.i < len(self.t) else None

    def take(self):
        tok = self.peek()
        if tok is None: raise MathError("unexpected end of formula")
        self.i += 1; return tok

    def row(self, until=None) -> str:
        out = []
        while self.peek() is not None and self.peek() != until:
            out.append(self.script(self.atom()))
        return "".join(out)

    def group(self) -> str:
        if self.take() != "{": raise MathError("expected {")
        body = self.row("}")
        if self.peek() != "}": raise MathError("missing }")
        self.i += 1
        return f"<mrow>{body}</mrow>"

    def arg(self) -> str:
        return self.group() if self.peek() == "{" else self.script_free_atom()

    def script_free_atom(self) -> str:
        return self.atom()

    def script(self, base: str) -> str:
        sub = sup = None
        while self.peek() in ("^", "_"):
            op = self.take(); arg = self.arg()
            if op == "^": sup = arg
            else: sub = arg
        if sub and sup: return f"<msubsup>{base}{sub}{sup}</msubsup>"
        if sup: return f"<msup>{base}{sup}</msup>"
        if sub: return f"<msub>{base}{sub}</msub>"
        return base

    def atom(self) -> str:
        tok = self.take()
        if tok == "{":
            self.i -= 1; return self.group()
        if tok == r"\frac":
            return f"<mfrac>{self.group()}{self.group()}</mfrac>"
        if tok.startswith("\\text{"):
            return f"<mtext>{html.escape(tok[6:-1])}</mtext>"
        if tok in SPACES: return f'<mspace width="{SPACES[tok]}"/>'
        if tok in SYMBOLS: return f"<mo>{SYMBOLS[tok]}</mo>" if tok != r"\sum" else f"<mo>{SYMBOLS[tok]}</mo>"
        if tok.startswith("\\"): raise MathError(f"unsupported command {tok}")
        if re.fullmatch(r"\d+(?:\.\d+)?", tok): return f"<mn>{tok}</mn>"
        if re.fullmatch(r"[A-Za-z]", tok): return f"<mi>{tok}</mi>"
        if tok in "+-=/<>(),[]|:": return f"<mo>{html.escape(tok if tok != '-' else '−')}</mo>"
        if tok in "}^_": raise MathError(f"unexpected {tok}")
        raise MathError(f"unsupported character {tok!r}")


def to_mathml(tex: str, display: bool = True) -> str:
    p = _Parser(tex)
    body = p.row()
    if p.peek() is not None: raise MathError("unbalanced braces")
    return f'<math display="{"block" if display else "inline"}" xmlns="http://www.w3.org/1998/Math/MathML"><mrow>{body}</mrow></math>'
