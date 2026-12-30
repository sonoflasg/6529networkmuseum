# Artificial After All contract-family method

**Draft v0.2 for review · 29 December 2026 · Not audited · Not approved · No authority to receive a gift**

This draft describes how the Museum would check ownership, transfers, sales and dependencies for the Artificial After All contract family. It responds to section 3 of the draft motion [Direct gifts of standalone Ethereum artworks](https://github.com/6529-Collections/6529networkmuseum/blob/main/notes/wip/2026-12-29-standalone-artwork-motion.md), which requires a published, versioned method for each contract family, an independent technical audit, passing examples of valid and rejected transactions, and a separate Museum TDH approval of the exact method and version. It follows the same structure as the Face to Face method draft v0.1 and builds on [PR #161](https://github.com/6529-Collections/6529networkmuseum/pull/161) at head `b6900cbc`. It approves no work, donor, family, registry entry or transfer.

Any change to this method, its checker or its reference digests requires a new version and renewed approval.

Changes from v0.1: ownership immediately before and after the transfer is now derived at transaction level from the same-block log sequence, and listing is checked at the start of the receipt transaction. See section 6.

## 1. Family definition and membership

The Artificial After All family is the set of child contracts created by the parent contract ArtificialAfterAll at `0xa7a3022249415e25752c4cf8696c2418defdf2db` on Ethereum mainnet. The artist describes 256 Artificials, each its own contract.

A contract is a member only if all of the following hold at one recorded finalized block:

1. The parent reports `isArtificial(child)` as true.
2. The child reports `parent()` equal to the ArtificialAfterAll parent.
3. The child's runtime code has the same length as the `Artificial` runtime bytecode compiled from the parent's verified source, 22,641 bytes.
4. Every byte in which the child's code differs from that compiled bytecode lies in an immutable slot or the CBOR metadata: the parent address at byte offsets 659–678, the seed, stored twice at offsets 717–748 and 2813–2844, or metadata bytes at offsets 22598–22602 and 22604–22629.
5. Both seed slots equal the child's `seed()`.
6. The parent slot equals the ArtificialAfterAll parent.

The template digest is the SHA-256 of the child's runtime code with both seed slots set to zero.

Checked at finalized block 26,737,009, all 256 children in the artist's published address list passed all six checks, with no failures. All 256 gave the template digest `abee3a833ffb269a847dcca1bb94108a7e961141e66474a16fcc39feb5c0df7f`, and all 256 carry the same metadata bytes. None of the 512 Face to Face children has the Artificial code length. Evidence: `evidence/membership_report.json`.

The address list is `artificials.txt` in the artist's Artificial After All repository (hanrgba/artificialafterall), retained as `evidence/membership/artificial-after-all-children.txt`. The independent audit should confirm that it is the complete set of children created by the parent.

## 2. Qualification under section 1

Each Artificial is one Ethereum mainnet contract with its own `owner()`. It has no token ledger and no token ID. Its owner alone can call `transferOwnership(address)`, `listForSale(uint256)` and `cancelFromSale()`. The marketplace code of `Artificial` is the same as that of `Face`.

The parent is a factory. It creates Artificials and lets the artist collect proceeds. It is not a member of the family and cannot be gifted under this route. The registrar must still establish from the artist's documentation, code and provenance that control of an Artificial conveys control of the work, and must apply the existing exclusions.

## 3. Identifier and finalized-block resolution

Use the Museum work key `eip155:1/nmwork1:` followed by the Artificial contract address in lowercase. Artificial After All 3DE6 gives `eip155:1/nmwork1:0xaf11b28dd2e5cd06b28a61b2090c548e06b73de6`.

Resolve the address, read its code and read its state at a recorded finalized block on Ethereum mainnet, identified by block number and block hash. Reads in this draft use the finalized block 26,737,009, hash `0x210e71f9ec4750abadae897ba6610d8606ec642eb6d321cdb9e574b224dc5426`, timestamp 29 December 2026 16:57 WAT. Each read used the block hash with `requireCanonical`.

## 4. Deployment, runtime code, interface source and dependencies

| Item | Record |
| --- | --- |
| Parent deployment | `0xc4d220413cffc190dbf06b3076d04f979aed9e992ed12e44f9ade983d16ac069`, block 24,881,317, block hash `0x3963420c364315d98579572238e7e22d567f1663765a8381352c6a046fd20330`, deployed by `0x9d61…2a6f`, 15 April 2026 00:26 WAT |
| Parent runtime code | 24,067 bytes, SHA-256 `9fd30587420a8882bffc876279a65d7b71ec4aa6b8a9f90d5c6660b4301a8ede`, Keccak-256 `5abfadad5265489ea5335a1ee7ef7464ed13b3dbaa63dda328965f2eea015b85` |
| Parent source | Sourcify reports a match for creation and runtime, verified 15 April 2026. Compiler solc 0.8.34, via IR, optimizer 200 runs, EVM Osaka. SHA-256 of the verified source `b87be5e7fc97b1d852b668844f1c8b46b2c9371d6fc59e5a7cabdc1b13f4380e` |
| Source discrepancy | The local copy from the artist's repository differs from the verified deployed source in one line: `thisMuch` is `0.01 ether` locally and `0.128 ether` in the deployed source. This draft uses the verified deployed source. |
| Parent compilation | Recompiled runtime differs from the deployed runtime in three 20-byte immutable slots holding the artist address `0x9d61…2a6f`, and in two CBOR metadata blocks. Sourcify records the same metadata difference between its recompiled and on-chain bytecode while reporting a match. |
| 3DE6 creation | `0x3c65e665bdf28b2ed3e71bc7425af2ec1841d0fe8fbd35ba567cabbde73f5f64`, block 24,881,482, block hash `0xedc1b943c842a079f736ed901784e1c36f5ec5865cab4697debec549c48970f3`, sent by `0x9d61…2a6f`, 15 April 2026 00:59 WAT. The child's `ArtificialCreated` is at log 101 and the parent's `Created` at log 102, naming 3DE6 as the first indexed argument. |
| 3DE6 runtime code | 22,641 bytes, SHA-256 `fcfb472269b341f6eaf849d9bf59fbd4d849d7932a56903b5110558cb7911168`, Keccak-256 `3394c97cf04c0b361185a54cabea2f663f1cc6487bcaf730d991b599dd160b16` |
| Child source | `Artificial` is defined in the parent's verified `ArtificialAfterAll.sol`. Sourcify has no verification record for 3DE6 itself. Recompiling the verified source reproduces 3DE6's code except the immutable parent and seed slots and the metadata bytes. |

Creation transactions are retained in `evidence/creation/`, runtime code in `evidence/code/`, and source and Sourcify records in `evidence/source/` and `evidence/sourcify/`.

An Artificial carries its model in its own bytecode and computes its image from its immutable seed. Its source stores the parent address but the rendering code does not call the parent. The parent is therefore a dependency for provenance and membership, not for output. The independent audit should confirm this.

## 5. Ownership reads

Read `owner()` and `currentOffer()` on the Artificial at the recorded finalized block. At block 26,737,009, Artificial After All 3DE6 was owned by `0x9d61…2a6f` and was not listed. The local event scan of Artificial After All records only the mint for 3DE6.

This read describes that block only. It does not establish the donor's authority, which belongs to the section 4 package for each gift.

## 6. Transfer and sale classification

The event topics and selectors are the same as for Face to Face: `OwnershipTransferred(address,address)` `0x8be0079c…457e0`, `SaleCompleted(uint256,address,address)` `0xdb87be53…8ed4`, `transferOwnership(address)` `0xf2fde38b`, `buyNow()` `0x9c3962f0`.

A transaction is a transfer of the work only if all of these hold:

1. The receipt succeeded and its block hash is canonical and finalized.
2. The work emitted exactly one `OwnershipTransferred`.
3. The work emitted no `SaleCompleted`.
4. The call path to the work is established through a supported wrapper, and it contains exactly one zero-value `transferOwnership` call to the work whose argument equals the event recipient.
5. For a direct call, the transaction sender is the event's previous owner.
6. The owner immediately before the transfer equals the previous owner, and the owner immediately after the transfer equals the recipient, derived at transaction level as described below.
7. The work was not listed at the start of the receipt transaction, derived as described below.

A transaction is rejected as a sale if the work emitted `SaleCompleted` or if the call to the work is `buyNow()`, even though a sale also emits `OwnershipTransferred`.

Supported wrappers in checker v0.1:

| Path | Decoding |
| --- | --- |
| Direct call to the Artificial | Outer `to` is the Artificial |
| DelegationManager `redeemDelegations` at `0xdb9b…7db3` | ABI decode of the execution array; ERC-7579 packed single execution, or packed batch when the mode call type is 1 |
| Safe `execTransaction` | ABI decode; supported when the operation is a call directly to the Artificial |
| Safe `execTransaction` with a delegatecall to MultiSend or MultiSendCallOnly 1.3.0 or 1.4.1 | Decode the packed `multiSend` transactions; a delegatecall inside the batch stops review |

Any other wrapper is unsupported. An unsupported path stops review until the wrapper is decoded and added in a new version.

If the receipt also contains asset transfer logs from other contracts, or inner calls to other contracts, the result is review, not acceptance. If `owner()` at the later custody observation differs from the recipient, or the work is listed then, the result is review.

### Transaction-level ownership

The motion requires ownership immediately before the transfer, at the finalized receipt block and at the later custody check. Ownership immediately before and immediately after the transfer is transaction-level. A read of `owner()` at the end of the previous block gives the owner at the start of the receipt block, and a read at the end of the receipt block gives the owner after every transaction in that block. These reads equal the state immediately before and after the transfer only if no other `OwnershipTransferred` for that work occurred in the same block.

For each receipt, collect every log emitted by the work in the receipt block and order them by transaction index and log index:

1. Start from `owner()` at the end of the previous block. Apply each `OwnershipTransferred` of the work earlier in the block in order. Each earlier log's previous owner must equal the current owner. The result is the owner immediately before the transfer.
2. The owner immediately after the transfer is the event recipient. If later `OwnershipTransferred` logs of the work exist in the same block, the first later log's previous owner must equal the recipient, consecutive later logs must chain, and the last later log's new owner must equal `owner()` at the end of the receipt block.
3. If the same-block logs are not recorded, or the sequence does not chain consistently, the result is review.

For all 15 retained examples, the work emitted exactly one `OwnershipTransferred` in its receipt block, and that log belongs to the example transaction. The block-before and block-end reads are therefore sufficient for these examples. Evidence: `evidence/block_logs/same_block_work_logs.json`.

### Listing before the transfer

A `transferOwnership` call cancels an active listing and emits `SaleCanceled` before `OwnershipTransferred`. The listing state immediately before the transfer is therefore not the listing at the end of the receipt block.

1. Start from `currentOffer()` at the end of the previous block.
2. Apply the work's listing logs in earlier transactions of the same block, in order: `ListedForSale` makes it listed; `SaleCanceled` or `SaleCompleted` makes it unlisted.
3. The result is the listing state at the start of the receipt transaction, which is the listing immediately before the transfer.

Outcome, consistent with the motion's requirement to verify cancellation of all listings before issuing transfer instructions:

- If the work was listed at the start of the receipt transaction, reject the receipt as a gift, even if the same transaction cancelled the listing. The listing was not cancelled before the transfer instructions.
- If the work emitted `SaleCanceled` in the receipt and was listed at the start of the transaction, record that log as part of the rejection.
- If the work emitted `SaleCanceled` in the receipt although it was not listed at the start of the transaction, the result is review.
- If the work is listed at the end of the receipt block or at the later custody observation, the result is review.

For the retained transfer examples, the work was not listed at the end of the previous block, and no listing logs appear in the receipt block. For the retained sale examples, the work was listed at the end of the previous block, as expected for a sale. Evidence: `evidence/receipt_observations.json`.

Accepting a transaction as a transfer does not establish gift intent. Documented gift intent and no consideration remain separate checks under section 5 of the motion.

The checker is `checker/family_receipt_check.py`, shared with the Face to Face method. It decodes wrappers structurally and takes finality, canonical block, owner reads and listing state from recorded chain observations in `evidence/receipt_observations.json`, and the same-block logs of the work from `evidence/block_logs/same_block_work_logs.json`.

## 7. Powers that alter control or output

From the verified source:

- Only the owner can transfer, list or cancel a listing. A transfer cancels an active listing.
- Anyone can call `buyNow()` at the exact active price. The price is credited to the seller's pending withdrawal on the Artificial.
- `withdraw()` pays a seller its pending proceeds. It does not change ownership.
- The Artificial fixes its seed and parent at deployment. The model weights are in its bytecode.
- The parent's artist can call `collect()` to take the parent's balance. The parent has no setter for an Artificial's owner.

The independent audit should confirm this list against the deployed code, including that no function can change an Artificial's image or owner other than through its own owner and marketplace functions.

## 8. Receipt matching

For each approved work, match the successful finalized transaction, its block hash, the emitting Artificial, the `OwnershipTransferred` log index, the previous owner and the recipient against the approved schedule. Check ownership immediately before the transfer at transaction level, as described in section 6, `owner()` at the finalized receipt block and `owner()` at the later custody check. Check the listing state at the start of the receipt transaction. Review intervening events and outstanding listings. Stop for unresolved discrepancies.

The approved receiving Safe and donor are inputs for each gift. They are not part of the family examples below.

## 9. Stop conditions

Stop and refer to independent review on any of these:

- empty code, or a child that fails any membership check;
- a runtime digest or template digest that differs from the approved family record;
- a change to the parent's runtime code after the recorded block;
- an unsupported wrapper, or a wrapper that cannot be decoded;
- a failed transaction, a non-canonical or unfinalized receipt block, or conflicting owner reads;
- a same-block ownership log sequence that does not chain consistently, which goes to review;
- a work listed at the start of the receipt transaction, which is rejected;
- a sale event or `buyNow()` call;
- a duplicate key, or an existing catalogue identity for the same work;
- any required Museum system that cannot represent the `nmwork1` key faithfully.

## 10. Valid and rejected examples

Retained mainnet receipts, checked offline by `checker/test_family_receipt_check.py`:

| Transaction | Work | Path | Result |
| --- | --- | --- | --- |
| `0x0544e355901beb2d8f3ba8711a8c64a21e86278c62953102cde3ebf40548c3e9` | `0xd432…c746` | Direct `transferOwnership`, log 115 | Accepted as a transfer |
| `0x12464e1d692d02a2f84eff42b0f271433d2946d8343e6e8d86d84722a9a39a5d` | `0x28e4…ff8a` | Direct `transferOwnership`, log 569 | Accepted as a transfer |
| `0x06263caed278ce67f8dbbfd0eadfb118882a230eaa2252fc3ce774dc985bbdb4` | `0x1fdd…d0bf` | Direct `transferOwnership`, log 641, from `0x9d61…2a6f` | Review: owner at the later observation differs from the recipient |
| `0x23a0990b40c48a529a83db3beaa432a174dcf22c409735f3bf8bf03795048b66` | `0xdae0…cf5c` | DelegationManager, log 160 | Accepted as a transfer |
| `0x79d7ced60f967b7313f1716856509eff77783ac4892f39e71668978d1668513d` | `0x32cf…650a` | DelegationManager, log 135 | Accepted as a transfer |
| `0xb65f1d2081975cad55323c9212702b3d34d2a0d7684dbac36a2f49c2eefca903` | `0x714f…7c66` | DelegationManager, log 322 | Accepted as a transfer |
| `0xcb8edb00a9a595d42c8cb6eee529dfca067eff127e52ad12650937feea877caa` | `0x0bc3…c7d4` | DelegationManager, log 702 | Accepted as a transfer |
| `0x759636a024573030259733a05ca89161ccef23f9f8f6f562c7938a76bac483ad` | `0xb11b…22cc` | Safe `0x6b89…5d78` (version 1.4.1) `execTransaction`, delegatecall to MultiSendCallOnly `0x9641…02e2`, log 689 | Review: two inner calls to another contract and two Art Blocks transfer logs in the same receipt |
| `0x01ec41b8210f052db4a1c384512b2f00fc49b7f4a43a249258671ee0e68cdbe9` | `0x0bb8…b663` | Direct `buyNow`, `SaleCompleted` log 121 | Rejected as a sale |
| `0x0299c690a8404fb21782eaea2ae5574d0624f6ad3f7d8d4750664568bcd987b9` | `0xdfe9…4ab4` | Direct `buyNow`, `SaleCompleted` log 346 | Rejected as a sale |
| `0x029c5d7d0691f6bc15597894478454895402437c03c6678d2cffe101776d2aaa` | `0xd677…0ddf` | Direct `buyNow`, `SaleCompleted` log 135 | Rejected as a sale |

The Safe path was confirmed with a `debug_traceTransaction` call trace, retained as `evidence/receipts/aaa_safe_transfer-0x759636a0.trace.json`. The trace shows the Safe calling the Artificial's `transferOwnership` and then two `transferFrom` calls on the Art Blocks contract.

The four Face to Face examples from PR #161 also pass through the same checker. No retained example changed result between v0.1 and v0.2.

The checker tests include labelled synthetic mutations of retained receipts, observations and same-block logs. They cover an unsupported wrapper, a non-canonical block, an unfinalized block, a failed transaction, a non-member emitter, a wrong expected recipient, and a listing at the end of the receipt block, which now goes to review. Transaction-level ownership tests cover an earlier same-block ownership change derived from the logs, an earlier change that does not match the event, a later same-block change, an inconsistent log sequence, missing same-block logs, and a block-before owner mismatch. Listing tests cover a listing at the end of the previous block, a listing earlier in the same block, a listing cancelled earlier in the same block, a cancellation inside the transfer transaction while listed, a `SaleCanceled` in the receipt without a prior listing, and a missing previous-block listing read. These mutations are synthetic tests, not mainnet evidence.

All 29 checker tests pass.

## 11. Remaining for the independent audit and Museum systems

The independent technical audit, which the proposer cannot perform, should:

- confirm the family definition, the membership checks and the completeness of the child list;
- confirm the source compilation, the immutable slot offsets and the metadata difference;
- review the wrapper decoders and the classification rules;
- confirm the powers listed in section 7;
- rerun the examples from an independent archive source.

The Museum systems must still be tested end to end with the same `nmwork1` key across proposal, receipt, catalogue, duplicate detection and publication. The route stays closed until those systems represent the key faithfully. Existing registry governance keeps authority over registration and publication.

Before each gift vote, section 4 of the motion requires an independent reviewer to simulate receipt and onward transfer with the intended Museum Safe. No Safe simulation has been run for an Artificial. The PR #161 simulation covered Face to Face 0041 only.

## 12. Open items

1. Independent technical audit of this method and checker.
2. Separate Museum TDH approval of this exact method and version.
3. Confirmation that the published 256-address list is the complete set of Artificials.
4. Explanation of the CBOR metadata difference between the recompiled and deployed Artificial After All bytecode, beyond Sourcify's record of it.
5. Real mainnet examples of a wrapped `buyNow` sale and a failed transaction for this family. None were found or collected.
6. End-to-end tests in the Museum proposal, receipt, catalogue, duplicate and publication systems.
7. Museum Safe simulation for an Artificial, by an independent reviewer.
8. Sourcify has no record for 3DE6 itself. The child source match rests on recompilation from the parent's verified source.
9. Batched multi-work gift handling: how one transaction or one schedule carrying several works is matched, including works from both families. Not implemented in v0.2.
10. Clarifying who qualifies as an independent auditor for the family method, and who qualifies as the independent reviewer for the Safe simulation. Not implemented in v0.2.
11. Real mainnet examples with another ownership change or listing change for the same work in the same block. None were found among the retained examples, so those cases are covered only by synthetic tests.
