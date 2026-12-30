# Han contract-family methods, evidence package (draft v0.2)

**Draft v0.2 for preliminary technical feedback. Not audited. Not submitted for approval.**

This folder contains draft methods for the Face to Face and Artificial After All contract families, with a shared checker and supporting evidence. It approves no work, donor, family, registry entry or transfer, and gives no authority to receive a gift.

## Contents

- `methods/face-to-face-method-v0.2.md`: Face to Face family method, draft v0.2.
- `methods/artificial-after-all-method-v0.2.md`: Artificial After All family method, draft v0.2.
- `checker/family_receipt_check.py`: shared offline receipt checker, v0.2.
- `checker/keccak256.py`: pure-Python implementation of Ethereum Keccak-256.
- `checker/test_family_receipt_check.py`: 29 tests. Tests named `synthetic_*` modify copies of retained receipts and are labelled synthetic; they are not mainnet evidence.
- `checker/test_keccak256.py`: 4 tests of Keccak-256 against known vectors and the event topics and function selectors used by the checker.
- `checker/run_examples.py`: runs the checker over the 15 retained example receipts.
- `checker/fixtures/`: retained mainnet receipts for the examples (4 Face to Face, 11 Artificial After All).
- `checker/pr161-copy/`: unchanged copy of the PR #161 contract-artwork profile tests (11 tests), schemas and fixtures, from head `b6900cbc`.
- `checker/run_pr161_tests.py`: runs those copied tests with the pure-Python Keccak-256.
- `evidence/`: receipt observations (including owner and listing state at the end of the previous block), same-block logs emitted by each example work, checker results, runtime code, creation receipts, source, Sourcify records, membership reports and child address lists.
- `compilation/`: verified sources, standard JSON compiler inputs, retained compiled runtime bytecode and compilation instructions (`compilation/README.md`).
- `requirements.txt`: pinned versions and SHA-256 hashes of jsonschema and its dependencies, used only by the copied PR #161 tests.
- `SHA256SUMS`: SHA-256 checksum of every other file in this package.

## Dependency change, 30 December 2026

The shared checker previously used pycryptodome for Keccak-256, and the package bundled the dependencies in a `vendor/` folder. The checker now uses `checker/keccak256.py`, which implements Ethereum's Keccak-256 with the standard library only. This differs from `hashlib.sha3_256`. The bundled `vendor/` folder has been removed. The copied PR #161 tests are unchanged; `checker/run_pr161_tests.py` supplies them with the same pure-Python Keccak-256.

Only the dependencies and packaging changed. Both methods remain v0.2, and the results for the 15 retained examples are unchanged.

## Reproduce

    ./reproduce.sh

The script verifies `SHA256SUMS`, runs the 33 checker tests using only the Python standard library, reruns the checker over the retained examples and compares the output with `evidence/checker_results.json`. For the 11 copied PR #161 tests, it creates a temporary virtual environment, installs the pinned dependencies with `pip install --require-hashes -r requirements.txt`, runs the tests and removes the temporary environment.

If PyPI cannot be reached, the script prints a clear message and skips the copied PR #161 tests; the standard-library checks still run. `REPRODUCE_OFFLINE=1 ./reproduce.sh` runs in this offline mode on purpose. If PyPI is reachable but the dependency installation fails, for example because of a hash mismatch, the script fails.

The script writes nothing into the package. It was tested with Python 3.13.5. The pinned dependencies for the copied PR #161 tests require Python 3.11 or later. Set `PYTHON=/path/to/python3` to choose the interpreter. If the script has lost its executable bit, run `bash reproduce.sh`.

## Decisions

The checker returns `accept_as_transfer`, `review` or `reject`. Accepting a transfer does not establish gift intent.

Full contract addresses are kept in the evidence files. Some prose shortens addresses.
