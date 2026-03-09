#!/usr/bin/env python3

import json
import re
import sys

try:
    import sympy as sp
    from sympy.parsing.sympy_parser import (
        convert_xor,
        implicit_multiplication_application,
        parse_expr,
        standard_transformations,
    )
except Exception as exc:  # pragma: no cover - startup failure path
    print(json.dumps({"error": f"SymPy is not installed: {exc}"}))
    sys.exit(2)

TRANSFORMATIONS = standard_transformations + (
    implicit_multiplication_application,
    convert_xor,
)

FUNCTIONS = {
    "sin": sp.sin,
    "cos": sp.cos,
    "tan": sp.tan,
    "log": sp.log,
    "ln": sp.log,
    "sqrt": sp.sqrt,
    "exp": sp.exp,
    "abs": sp.Abs,
}

CONSTANTS = {
    "pi": sp.pi,
    "e": sp.E,
}

RESERVED = {**FUNCTIONS, **CONSTANTS}
NAME_RE = re.compile(r"[A-Za-z_]\w*")


def default_variable(operation, expression):
    if operation not in {"differentiate", "integrate", "solve"}:
        return None

    tokens = [token for token in NAME_RE.findall(expression or "") if token not in RESERVED]
    return tokens[0] if tokens else "x"


def build_local_dict(expression, variable_name):
    local_dict = dict(RESERVED)

    for token in NAME_RE.findall(expression or ""):
        if token not in local_dict:
            local_dict[token] = sp.symbols(token)

    if variable_name and variable_name not in local_dict:
        local_dict[variable_name] = sp.symbols(variable_name)

    return local_dict


def parse_expression(expression, variable_name):
    local_dict = build_local_dict(expression, variable_name)
    return parse_expr(
        expression,
        transformations=TRANSFORMATIONS,
        local_dict=local_dict,
        evaluate=False,
    )


def solve_problem(operation, expression, variable_name):
    parsed = parse_expression(expression, variable_name)
    symbol = sp.symbols(variable_name) if variable_name else None

    if operation == "evaluate":
        computed = sp.N(parsed) if not parsed.free_symbols else sp.simplify(parsed)
        return {
            "result": sp.sstr(computed),
            "latex": sp.latex(computed),
            "repr": sp.srepr(computed),
            "variable": variable_name,
        }

    if operation == "simplify":
        computed = sp.simplify(parsed)
        return {
            "result": sp.sstr(computed),
            "latex": sp.latex(computed),
            "repr": sp.srepr(computed),
            "variable": variable_name,
        }

    if operation == "factor":
        computed = sp.factor(parsed)
        return {
            "result": sp.sstr(computed),
            "latex": sp.latex(computed),
            "repr": sp.srepr(computed),
            "variable": variable_name,
        }

    if operation == "expand":
        computed = sp.expand(parsed)
        return {
            "result": sp.sstr(computed),
            "latex": sp.latex(computed),
            "repr": sp.srepr(computed),
            "variable": variable_name,
        }

    if operation == "differentiate":
        symbol = symbol or sp.symbols("x")
        computed = sp.diff(parsed, symbol)
        return {
            "result": sp.sstr(computed),
            "latex": sp.latex(computed),
            "repr": sp.srepr(computed),
            "variable": str(symbol),
        }

    if operation == "integrate":
        symbol = symbol or sp.symbols("x")
        computed = sp.integrate(parsed, symbol)
        return {
            "result": sp.sstr(computed),
            "latex": sp.latex(computed),
            "repr": sp.srepr(computed),
            "variable": str(symbol),
        }

    if operation == "solve":
        symbol = symbol or sp.symbols("x")

        if "=" in expression:
            lhs, rhs = expression.split("=", 1)
            equation = sp.Eq(parse_expression(lhs, variable_name), parse_expression(rhs, variable_name))
        else:
            equation = parsed

        solved = sp.solve(equation, symbol)
        solutions = solved if isinstance(solved, list) else [solved]
        serialized = [sp.sstr(item) for item in solutions]
        latex = [sp.latex(item) for item in solutions]

        if not serialized:
            result = "no solutions"
        elif len(serialized) == 1:
            result = serialized[0]
        else:
            result = ", ".join(serialized)

        return {
            "result": result,
            "latex": ", ".join(latex) if latex else None,
            "repr": sp.srepr(equation),
            "solutions": serialized,
            "variable": str(symbol),
        }

    raise ValueError(f"Unsupported operation: {operation}")


def main():
    if len(sys.argv) > 1:
        payload = json.loads(sys.argv[1])
    else:
        payload = json.load(sys.stdin)

    operation = payload.get("operation")
    expression = payload.get("expression", "").strip()
    variable_name = payload.get("variable") or default_variable(operation, expression)

    if not operation or not expression:
        print(json.dumps({"error": "Both operation and expression are required."}))
        sys.exit(1)

    try:
        result = solve_problem(operation, expression, variable_name)
    except Exception as exc:  # pragma: no cover - runtime failure path
        print(json.dumps({"error": str(exc)}))
        sys.exit(1)

    print(json.dumps(result))


if __name__ == "__main__":
    main()
