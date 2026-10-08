"""Stable upstream version selection regressions."""
import importlib.util
from pathlib import Path

spec = importlib.util.spec_from_file_location("upstream", Path("scripts/upstream.py"))
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


def tag(name):
    return {"name": name, "commit": {"sha": "a" * 40}}


excluded = ("v99.0-beta", "v99.0-BETA1", "v99.0-alpha", "v99.0-ALPHA.2", "v99.0-rc", "v99.0-RC4")
assert all(module.version_key(name) is None for name in excluded)
assert module.select_latest([tag(name) for name in ("v0.9.3", "v0.10", "v0.11", *excluded)])["tag"] == "v0.11"
assert module.select_latest([tag("v1.9"), tag("v1.10")])["tag"] == "v1.10"
assert module.select_latest([tag("v0.11"), tag("v0.11.1")])["tag"] == "v0.11.1"
for candidates in ([tag(name) for name in excluded], [tag("main")]):
    try:
        module.select_latest(candidates)
    except ValueError:
        pass
    else:
        raise AssertionError("Expected no stable release tag")
try:
    module.select_latest([{"name": "v1.0", "commit": {"sha": "not-a-commit"}}])
except ValueError:
    pass
else:
    raise AssertionError("Invalid source commit accepted")
print("Numeric latest version, case-insensitive alpha/beta/rc exclusion, empty selection and commit validation: passed")
