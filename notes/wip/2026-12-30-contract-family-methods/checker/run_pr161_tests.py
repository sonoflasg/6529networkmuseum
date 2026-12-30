"""Run the unchanged PR #161 tests with the package's pure-Python Keccak-256.

The copied tests import Crypto.Hash.keccak. This runner registers a minimal adapter under that
name, backed by checker/keccak256.py, so the copied test file stays unchanged and pycryptodome is
not needed. jsonschema is still required.
"""
import sys
import types
import unittest
from pathlib import Path

CHECKER = Path(__file__).resolve().parent
ROOT = CHECKER / "pr161-copy"
sys.dont_write_bytecode = True
sys.path.insert(0, str(CHECKER))
sys.path.insert(0, str(ROOT))

from keccak256 import keccak256_bytes


class _Digest:
    def __init__(self, digest_bits=256, data=b""):
        if digest_bits != 256:
            raise ValueError("only Keccak-256 is supported")
        self._data = bytearray(data)

    def update(self, data):
        self._data += data

    def digest(self):
        return keccak256_bytes(bytes(self._data))

    def hexdigest(self):
        return self.digest().hex()


def install_adapter():
    crypto = types.ModuleType("Crypto")
    crypto.__path__ = []
    hash_pkg = types.ModuleType("Crypto.Hash")
    hash_pkg.__path__ = []
    keccak = types.ModuleType("Crypto.Hash.keccak")
    keccak.new = _Digest
    crypto.Hash = hash_pkg
    hash_pkg.keccak = keccak
    sys.modules["Crypto"] = crypto
    sys.modules["Crypto.Hash"] = hash_pkg
    sys.modules["Crypto.Hash.keccak"] = keccak


if __name__ == "__main__":
    install_adapter()
    suite = unittest.defaultTestLoader.loadTestsFromName("tests.test_contract_artwork_profile")
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    sys.exit(0 if result.wasSuccessful() else 1)
