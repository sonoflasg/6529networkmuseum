# Face to Face contract-family method

**Draft v0.2 for review · 29 December 2026 · Not audited · Not approved · No authority to receive a gift**

This draft describes how the Museum would check ownership, transfers, sales and dependencies for the Face to Face contract family. It responds to section 3 of the draft motion [Direct gifts of standalone Ethereum artworks](https://github.com/6529-Collections/6529networkmuseum/blob/main/notes/wip/2026-12-29-standalone-artwork-motion.md), which requires a published, versioned method for each contract family, an independent technical audit, passing examples of valid and rejected transactions, and a separate Museum TDH approval of the exact method and version. It builds on [PR #161](https://github.com/6529-Collections/6529networkmuseum/pull/161) at head `b6900cbc`. It approves no work, donor, family, registry entry or transfer.

Any change to this method, its checker or its reference digests requires a new version and renewed approval.

Changes from v0.1: ownership immediately before and after the transfer is now derived at transaction level from the same-block log sequence, and listing is checked at the start of the receipt transaction. See section 6.

## 1. Family definition and membership

The Face to Face family is the set of child contracts created by the parent contract FaceToFace at `0x42348fa4f0f60a04dd9e7468650728fabaccc796` on Ethereum mainnet. The artist describes 512 Faces, each its own contract.

A contract is a member only if all of the following hold at one recorded finalized block:

1. The parent reports `isFace(child)` as true.
2. The child reports `parent()` equal to the FaceToFace parent.
3. The child's runtime code has the same length as the `Face` runtime bytecode compiled from the parent's verified source, 5,023 bytes.
4. Every byte in which the child's code differs from that compiled bytecode lies in an immutable slot: the seed, stored twice at byte offsets 1876–1907 and 2589–2620, or the parent address, stored twice at offsets 1944–1963 and 2532–2551.
5. Both seed slots equal the child's `seed()`.
6. Both parent slots equal the FaceToFace parent.

The template digest is the SHA-256 of the child's runtime code with both seed slots set to zero. Every member shares one template digest, because the parent address is the same for all Faces.

Checked at finalized block 26,737,009, all 512 children in the local Face list passed all six checks, with no failures. All 512 gave the template digest `04253f3c2546d412e25e95e5501328e88bb9320db3f29c3eb68889831b2f7623`. None of the 256 Artificial After All children has the Face code length. Evidence: `evidence/membership_report.json`.

The Face list is retained as `evidence/membership/face-to-face-children.txt`. The independent audit should confirm that this list is the complete set of children created by the parent.

## 2. Qualification under section 1

Each Face is one Ethereum mainnet contract with its own `owner()`. The Face has no token ledger and no token ID. Its owner alone can call `transferOwnership(address)`, `listForSale(uint256)` and `cancelFromSale()`. A direct transfer therefore moves control of that one work.

The parent is a collection contract. It creates Faces, holds the trained network and collects mint proceeds. It is not a member of the family and cannot be gifted under this route. The registrar must still establish from the artist's documentation, code and provenance that control of a Face conveys control of the work, and must apply the existing exclusions.

## 3. Identifier and finalized-block resolution

Use the Museum work key `eip155:1/nmwork1:` followed by the Face contract address in lowercase, as proposed in PR #161 and kept by the draft motion. For example, Face to Face 0041 gives `eip155:1/nmwork1:0x8e428672f169be2245c82d07ecfd312fcec40041`, and Face to Face D89E gives `eip155:1/nmwork1:0xc409a0e364359978c6ad49adf34fb16376c4d89e`.

Resolve the address, read its code and read its state at a recorded finalized block on Ethereum mainnet, identified by block number and block hash. Reads in this draft use the finalized block 26,737,009, hash `0x210e71f9ec4750abadae897ba6610d8606ec642eb6d321cdb9e574b224dc5426`, timestamp 29 December 2026 16:57 WAT. Each read used the block hash with `requireCanonical`.

## 4. Deployment, runtime code, interface source and dependencies

| Item | Record |
| --- | --- |
| Parent deployment | `0x709b0a44ccca817d24a26c7d9f716d91ff2a9f17ba01cffdf7aee5d0c825cb1c`, block 26,485,290, block hash `0x3adc5f01088bbf48a82f0ef3b1dd0107b2aba0633dd9c3bdcc4f1b15929ef9ad`, deployed by `0x9d61…2a6f`, 24 November 2026 14:22 WAT |
| Parent runtime code | 14,549 bytes, SHA-256 `174f8d71d6af07f17809e06abf6c11482965896e895453fee9a9990dbe782630`, Keccak-256 `0b1970d8c88e6bc4858715510cacb076b2a8d14fa5fff9ae26eaec71b5b3310f` |
| Parent source | Sourcify reports a match for creation and runtime, verified 26 November 2026. Compiler solc 0.8.38, via IR, optimizer 200 runs, EVM Prague, metadata hash none. The verified source is identical to the local copy. SHA-256 `58fbc5c240a526cf728dc2a28fefe1f8a99b060dd6e92359a358d6736af52246` |
| Parent compilation | Recompiled runtime differs from the deployed runtime only in five 20-byte immutable slots, each holding the artist address `0x9d61…2a6f` |
| 0041 creation | `0x8202fdc97ef0eac3fb4da01329cedd6d5f0a221b948eb415f58c54620a3a4aca`, block 26,500,967, block hash `0xb31d6a061251cf7009992e0cb9bab6438cfb291f2f028fe801a08721d8ff371c`. The child's `FaceCreated` is at log 433 and the parent's `Created` at log 434, naming 0041 as the first indexed argument. |
| 0041 runtime code | 5,023 bytes, SHA-256 `ad46f262e7f0427a0c857acddf139183769f7314c8ee3611aa397c41d4b101c2`, Keccak-256 `a9f7113eeec5c666eceb088c7db3cf74e5fc4269f12431e139aab2b1a0c2eb3f` |
| D89E creation | `0x1ef46d89f12d7b01ea6916f1c9143f0d1cf36fe30a029da28f19591d85a0f79e`, block 26,491,617, block hash `0xfc635938b8d2bb0724a1082efc94095c6dc8c6b9cb1c7d1ea283f35aff0e3efd`, sent by `0x9d61…2a6f`, 25 November 2026 11:32 WAT. The child's `FaceCreated` is at log 1117 and the parent's `Created` at log 1118. |
| D89E runtime code | 5,023 bytes, SHA-256 `0014524625b7af02c169d29184c557833d55cbe8e881f381e9a5c4d5a018c6f6`, Keccak-256 `e47fdbf660a7d48f7b70af485a3476b4d6bfba5fe7af311d9e4510993a830156` |
| Child source | `Face` is defined in the parent's verified `FaceToFace.sol`. Sourcify has no verification record for 0041 or D89E themselves. Recompiling the verified source reproduces each child's code except the immutable seed and parent slots. |

Creation transactions are retained in `evidence/creation/`, runtime code in `evidence/code/`, and source and Sourcify records in `evidence/source/` and `evidence/sourcify/`.

A Face renders by reading the parent. Its code calls the parent's `dreamSpace()`, `firstLayer()` and `secondLayer(uint256)` with `staticcall`. The parent is therefore a dependency of the work's output, and the parent's runtime digest is part of the family record. The child's seed and parent are immutable.

## 5. Ownership reads

Read `owner()` and `currentOffer()` on the Face at the recorded finalized block. At block 26,737,009:

| Work | Owner | Listed |
| --- | --- | --- |
| Face to Face 0041 | `0x9d61…2a6f` | No |
| Face to Face D89E | `0x9d61…2a6f` | No |

These reads describe that block only. They do not establish the donor's authority, which belongs to the section 4 package for each gift.

## 6. Transfer and sale classification

Event topics and selectors are the same as in PR #161: `OwnershipTransferred(address,address)` `0x8be0079c…457e0`, `SaleCompleted(uint256,address,address)` `0xdb87be53…8ed4`, `transferOwnership(address)` `0xf2fde38b`, `buyNow()` `0x9c3962f0`.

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
| Direct call to the Face | Outer `to` is the Face |
| DelegationManager `redeemDelegations` at `0xdb9b…7db3` | ABI decode of the execution array; ERC-7579 packed single execution, or packed batch when the mode call type is 1 |
| Safe `execTransaction` | ABI decode; supported when the operation is a call directly to the Face |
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

The checker is `checker/family_receipt_check.py`, derived from the PR #161 tests. Unlike that draft, it decodes wrappers structurally and takes finality, canonical block, owner reads and listing state from recorded chain observations in `evidence/receipt_observations.json`, and the same-block logs of the work from `evidence/block_logs/same_block_work_logs.json`.

## 7. Powers that alter control or output

From the verified source and PR #161:

- Only the owner can transfer, list or cancel a listing. A transfer cancels an active listing.
- Anyone can call `buyNow()` at the exact active price. The price is credited to the seller's pending withdrawal on the Face.
- `withdraw()` pays a seller its pending proceeds. It does not change ownership.
- The Face fixes its seed and parent at deployment. PR #161 records that the reviewed child exposes no artist override, upgrade or seizure function.
- The parent reads its trained network to the Face. The parent reports `frozen()` true at block 26,737,009, and the source allows only one freeze, by the artist.
- The parent's artist can call `collect()` to take the parent's balance. The parent has no setter for a Face's owner.

The independent audit should confirm this list against the deployed code.

## 8. Receipt matching

For each approved work, match the successful finalized transaction, its block hash, the emitting Face, the `OwnershipTransferred` log index, the previous owner and the recipient against the approved schedule. Check ownership immediately before the transfer at transaction level, as described in section 6, `owner()` at the finalized receipt block and `owner()` at the later custody check. Check the listing state at the start of the receipt transaction. Review intervening events and outstanding listings. Stop for unresolved discrepancies.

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
| `0xbba9a23007a2b45073c4fc7761a9951769528e27524d462695cfa59cbcbc4ad7` | Face `0xbac5…c87d` | Direct `transferOwnership`, log 149 | Accepted as a transfer |
| `0x4c505d49d376c832a8d87197d90192b360fd1d52cc5643771942f2514ad01782` | Face 439 `0x259a…5f7a` | DelegationManager, log 33, into Safe `0x5078…dd93` | Accepted as a transfer |
| `0x60cdc00c10fcff6114047d79862dd01fb9c8b0e0d760cbfbfe912bb508642375` | Face 0041 | Direct `buyNow`, `SaleCompleted` log 187 | Rejected as a sale |
| `0x8980fccbb738b5795117367766cc13f21e8cf7552ec97c9c36385d881510a9bc` | Face `0xdab7…daf2` | DelegationManager `buyNow`, `SaleCompleted` log 191 | Rejected as a sale |

No retained example changed result between v0.1 and v0.2.

The checker tests include labelled synthetic mutations of retained receipts, observations and same-block logs. They cover an unsupported wrapper, a non-canonical block, an unfinalized block, a failed transaction, a non-member emitter, a wrong expected recipient, and a listing at the end of the receipt block, which now goes to review. Transaction-level ownership tests cover an earlier same-block ownership change derived from the logs, an earlier change that does not match the event, a later same-block change, an inconsistent log sequence, missing same-block logs, and a block-before owner mismatch. Listing tests cover a listing at the end of the previous block, a listing earlier in the same block, a listing cancelled earlier in the same block, a cancellation inside the transfer transaction while listed, a `SaleCanceled` in the receipt without a prior listing, and a missing previous-block listing read. These mutations are synthetic tests, not mainnet evidence.

All 29 checker tests pass. The unchanged copy of the PR #161 tests, `checker/pr161-copy/tests/test_contract_artwork_profile.py`, passes its 11 tests.

## 11. Remaining for the independent audit and Museum systems

The independent technical audit, which the proposer cannot perform, should:

- confirm the family definition, the membership checks and the completeness of the child list;
- confirm the source compilation and the immutable slot offsets;
- review the wrapper decoders and the classification rules;
- confirm the powers listed in section 7;
- rerun the examples from an independent archive source.

The Museum systems must still be tested end to end with the same `nmwork1` key across proposal, receipt, catalogue, duplicate detection and publication. The PR #161 tests apply the standalone branch only to in-memory copies of three schema fragments. The route stays closed until those systems represent the key faithfully. Existing registry governance keeps authority over registration and publication.

Before each gift vote, section 4 of the motion requires an independent reviewer to simulate receipt and onward transfer with the intended Museum Safe. PR #161 records a proposer simulation for 0041 at block 26,692,636. It is not an independent review, and it does not cover D89E.

## 12. Open items

1. Independent technical audit of this method and checker.
2. Separate Museum TDH approval of this exact method and version.
3. Confirmation that the 512-address list is the complete set of Faces.
4. Real mainnet examples of a failed transaction, a Safe `execTransaction` transfer of a Face, and a transfer with other assets in the same receipt. None were collected for this family.
5. End-to-end tests in the Museum proposal, receipt, catalogue, duplicate and publication systems.
6. Independent Safe simulation for each gift, including D89E.
7. Sourcify has no record for the child contracts. The child source match rests on recompilation from the parent's verified source.
8. Face to Face parent storage and model digest, and reproduction of a reference output from the parent model and the Face seed. Not implemented in v0.2.
9. Batched multi-work gift handling: how one transaction or one schedule carrying several works is matched, including works from both families. Not implemented in v0.2.
10. Clarifying who qualifies as an independent auditor for the family method, and who qualifies as the independent reviewer for the Safe simulation. Not implemented in v0.2.
11. Real mainnet examples with another ownership change or listing change for the same work in the same block. None were found among the retained examples, so those cases are covered only by synthetic tests.
