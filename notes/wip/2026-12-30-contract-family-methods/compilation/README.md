# Source compilation

The tests in `reproduce.sh` do not recompile. They use the compiled runtime bytecode retained in `compilation/compiled-artifacts/`. To reproduce the compilation:

1. Obtain the official solc binaries from https://binaries.soliditylang.org/ (Linux amd64 builds are under `linux-amd64/`) and check them with `sha256sum`:
   - Face to Face: solc 0.8.38+commit.1835d247, SHA-256 `65c3180a336eabb6bdc4bbd49cc405aeb233976964ae6c11fba2a6c8be8f3243` (linux-amd64 build used).
   - Artificial After All: solc 0.8.34+commit.80d5c536, SHA-256 `d40adc6f9fdbb22a97d32a02fa05688bf2ee7886affc48c9851b0afd4a726b39` (linux-amd64 build used).
   Compiler binaries are not included in this package.
2. From this folder, compile the retained standard JSON inputs:

       solc-0.8.38 --standard-json face-to-face-standard-json-input.json > face-to-face-output.json
       solc-0.8.34 --standard-json artificial-after-all-standard-json-input.json > artificial-after-all-output.json

   The inputs contain the verified parent sources and the compiler settings recorded by Sourcify. Face to Face: via IR, optimizer 200 runs, EVM Prague, metadata hash none. Artificial After All: via IR, optimizer 200 runs, EVM Osaka.
3. Compare `contracts[*][*].evm.deployedBytecode.object` with `compiled-artifacts/face-to-face.json` and `compiled-artifacts/artificial-after-all.json`, which map contract names to runtime bytecode.

The source files `FaceToFace.sol` and `ArtificialAfterAll.sol` are the verified parent sources from Sourcify. `Face.sol` and `Artificial.sol` are the artist's separate child source files, kept for reference. The local `ArtificialAfterAll.sol` from the artist's repository differs from the verified deployed source in the `thisMuch` constant; the verified source is used here.

Membership comparison: each child's runtime code at finalized block 26,737,009 was compared with the compiled child runtime. Differences were allowed only in the immutable seed and parent slots and, for Artificial After All, the CBOR metadata. The result is in `evidence/membership_report.json`. The full set of child runtime codes (about 16 MB) is not included; the child address lists are in `evidence/membership/`.

## Hashing

Compilation itself needs none of the Python packages in `requirements.txt`. The checker derives Ethereum event topics and function selectors with `checker/keccak256.py`, a pure-Python Keccak-256 implementation. Do not use `hashlib.sha3_256` for this purpose. The file, runtime and template digests recorded as SHA-256 in the methods and in `SHA256SUMS` are ordinary SHA-256 hashes.

Event topics can be recomputed without any third-party package, from the package root:

    python3 -c "import sys; sys.path.insert(0, 'checker'); from keccak256 import keccak256_bytes; print(keccak256_bytes(b'OwnershipTransferred(address,address)').hex())"

If compiler output is written inside this package, store it outside the package or remove it afterwards; `SHA256SUMS` covers only the files distributed here.
