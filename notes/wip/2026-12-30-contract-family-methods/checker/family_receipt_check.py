"""Contract-family receipt checker for standalone Ethereum artworks (draft v0.2).

Derived from the PR #161 draft tests/test_contract_artwork_profile.py (head b6900cbc), copied
unchanged into pr161-copy/tests/test_contract_artwork_profile.py. Changes from that draft:

1. Inner calls are decoded structurally for three supported wrappers instead of a byte-pattern
   search: DelegationManager redeemDelegations, Safe execTransaction, and Safe execTransaction
   with a delegatecall to MultiSend multiSend. Any other wrapper is unsupported and stops review.
2. Finality, canonical block, owner before the transfer, owner at the receipt block, owner at the
   later custody observation, and listing state come from recorded chain observations
   (receipt_observations.json), not from assumptions.
3. Other non-work asset movements in the same receipt (ERC-20/721 Transfer, ERC-1155
   TransferSingle/TransferBatch, ETH value) are reported for review.
4. Family membership of the emitting contract is an input from the membership check.

v0.2 changes:

5. Ownership immediately before and after the transfer is transaction-level. The owner read at the
   end of the previous block is carried forward through the work's OwnershipTransferred logs earlier
   in the same block, and the owner read at the end of the receipt block is checked back through
   later logs in the same block. If the same-block logs are missing, or the log sequence does not
   chain consistently, the result is review.
6. Listing immediately before the transfer is the listing at the end of the previous block, updated
   by the work's ListedForSale, SaleCanceled and SaleCompleted logs in earlier transactions of the
   same block. A work listed at the start of the receipt transaction is rejected, even if the same
   transaction cancelled the listing, because listings must be cancelled before transfer
   instructions. A SaleCanceled emitted by the work in the receipt is recorded.

Offline: reads only retained fixtures. Not audited. Not approved.
"""

import json
from pathlib import Path

from keccak256 import keccak256_bytes

HERE = Path(__file__).resolve().parent
PREFIX = "eip155:1/nmwork1:"

DELEGATION_MANAGER = "0xdb9b1e94b5b69df7e401ddbede43491141047db3"
# MultiSend and MultiSendCallOnly 1.4.1 and 1.3.0 canonical deployments.
MULTISEND = {
    "0x38869bf66a61cf6bdb996a6ae40d5853fd43b526",  # MultiSend 1.4.1
    "0x9641d764fc13c8b624c04430c7356c1c7c8102e2",  # MultiSendCallOnly 1.4.1
    "0xa238cbeb142c10ef7ad8442c6d1f9e89e07e7761",  # MultiSend 1.3.0
    "0x40a2accbd92bca938b02010e17a5b8929b49130d",  # MultiSendCallOnly 1.3.0
}


def keccak256(text):
    return "0x" + keccak256_bytes(text.encode("ascii")).hex()


TOPIC_OWNERSHIP = keccak256("OwnershipTransferred(address,address)")
TOPIC_SALE = keccak256("SaleCompleted(uint256,address,address)")
TOPIC_LISTED = keccak256("ListedForSale(uint256,address)")
TOPIC_CANCEL = keccak256("SaleCanceled(address)")
TOPIC_ERC_TRANSFER = keccak256("Transfer(address,address,uint256)")
TOPIC_1155_SINGLE = keccak256("TransferSingle(address,address,address,uint256,uint256)")
TOPIC_1155_BATCH = keccak256("TransferBatch(address,address,address,uint256[],uint256[])")
SEL_TRANSFER = keccak256("transferOwnership(address)")[:10]
SEL_BUY = keccak256("buyNow()")[:10]
SEL_REDEEM = keccak256("redeemDelegations(bytes[],bytes32[],bytes[])")[:10]
SEL_EXEC = keccak256("execTransaction(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,bytes)")[:10]
SEL_MULTISEND = keccak256("multiSend(bytes)")[:10]


def word(data, i):
    return data[32 * i:32 * (i + 1)]


def u(b):
    return int.from_bytes(b, "big")


def addr_word(b):
    return "0x" + b[-20:].hex()


def topic_addr(t):
    return "0x" + t[-40:].lower()


# ---------- ABI helpers ----------

def read_bytes_array(data, offset):
    n = u(data[offset:offset + 32])
    base = offset + 32
    out = []
    for i in range(n):
        rel = u(data[base + 32 * i:base + 32 * i + 32])
        start = base + rel
        ln = u(data[start:start + 32])
        out.append(data[start + 32:start + 32 + ln])
    return out


def decode_packed_single(b):
    # ERC-7579 single execution: target (20) || value (32) || callData
    if len(b) < 52:
        raise ValueError("short execution")
    return [{"target": "0x" + b[:20].hex(), "value": u(b[20:52]), "data": b[52:]}]


def decode_packed_batch(b):
    # ERC-7579 batch execution: packed (target (20) || value (32) || uint256 dataLength || callData)[]
    out, p = [], 0
    while p < len(b):
        if len(b) - p < 84:
            raise ValueError("short batch execution")
        target = "0x" + b[p:p + 20].hex()
        value = u(b[p + 20:p + 52])
        dl = u(b[p + 52:p + 84])
        out.append({"target": target, "value": value, "data": b[p + 84:p + 84 + dl]})
        p += 84 + dl
    return out


def decode_delegations(input_hex):
    data = bytes.fromhex(input_hex[10:])
    modes_off = u(data[32:64])
    exec_off = u(data[64:96])
    n_modes = u(data[modes_off:modes_off + 32])
    modes = [data[modes_off + 32 + 32 * i:modes_off + 64 + 32 * i] for i in range(n_modes)]
    execs = read_bytes_array(data, exec_off)
    calls = []
    for mode, ex in zip(modes, execs):
        call_type = mode[0]
        if mode[1] != 0x00:
            raise ValueError(f"unsupported delegation exec type 0x{mode[1]:02x}")
        if call_type == 0x00:
            calls += decode_packed_single(ex)
        elif call_type == 0x01:
            calls += decode_packed_batch(ex)
        else:
            raise ValueError(f"unsupported delegation call type 0x{call_type:02x}")
    return calls


def decode_exec_transaction(input_hex):
    data = bytes.fromhex(input_hex[10:])
    to = addr_word(data[0:32])
    value = u(data[32:64])
    off = u(data[64:96])
    operation = u(data[96:128])
    ln = u(data[off:off + 32])
    inner = data[off + 32:off + 32 + ln]
    return {"to": to, "value": value, "operation": operation, "data": inner}


def decode_multisend(payload):
    if "0x" + payload[:4].hex() != SEL_MULTISEND:
        raise ValueError("delegatecall target payload is not multiSend")
    data = payload[4:]
    off = u(data[0:32])
    ln = u(data[off:off + 32])
    packed = data[off + 32:off + 32 + ln]
    out, p = [], 0
    while p < len(packed):
        op = packed[p]
        to = "0x" + packed[p + 1:p + 21].hex()
        value = u(packed[p + 21:p + 53])
        dl = u(packed[p + 53:p + 85])
        out.append({"operation": op, "target": to, "value": value, "data": packed[p + 85:p + 85 + dl]})
        p += 85 + dl
    return out


def call_path(tx, work):
    """Return (path label, list of calls to the work, notes)."""
    to = (tx["to"] or "").lower()
    inp = tx["input"].lower()
    sel = inp[:10]
    notes = []
    if to == work:
        return "direct", [{"target": work, "value": int(tx["value"], 16), "data": bytes.fromhex(inp[2:])}], notes
    try:
        if to == DELEGATION_MANAGER and sel == SEL_REDEEM:
            calls = decode_delegations(inp)
            label = "delegation_manager"
        elif sel == SEL_EXEC:
            ex = decode_exec_transaction(inp)
            if ex["operation"] == 0 and ex["to"] == work:
                calls = [{"target": work, "value": ex["value"], "data": ex["data"]}]
                label = "safe_exec"
            elif ex["operation"] == 1 and ex["to"] in MULTISEND:
                inner = decode_multisend(ex["data"])
                if any(c["operation"] != 0 for c in inner):
                    notes.append("multiSend contains a delegatecall")
                calls = [{"target": c["target"], "value": c["value"], "data": c["data"]} for c in inner]
                label = "safe_multisend"
            else:
                return "unsupported", [], [f"Safe execTransaction to {ex['to']} operation {ex['operation']} not supported"]
        else:
            return "unsupported", [], [f"outer call to {to} selector {sel} is not a supported wrapper"]
    except Exception as e:  # malformed wrapper calldata
        return "unsupported", [], [f"wrapper decode failed: {e}"]
    to_work = [c for c in calls if c["target"] == work]
    others = [c for c in calls if c["target"] != work]
    if others:
        notes.append(f"{len(others)} inner call(s) to other contracts")
    return label, to_work, notes


def selector_of(data):
    return "0x" + data[:4].hex()


def _order(log):
    return (int(log["transactionIndex"], 16), int(log["logIndex"], 16))


def same_block_state(work, target_tx, target_log, obs_work, block_logs):
    """Derive transaction-level ownership and listing state around one transfer.

    block_logs: every log emitted by the work in the receipt block, as returned by eth_getLogs.
    Returns dict with derived values and lists of problems (reject) and review notes.
    """
    out = {"problems": [], "review": []}
    if block_logs is None:
        out["review"].append("same-block logs of the work not recorded")
        return out
    logs = sorted([l for l in block_logs if l["address"].lower() == work], key=_order)
    for l in logs:
        if l["blockHash"] != obs_work.get("_block_hash", l["blockHash"]):
            out["problems"].append("same-block log from a different block hash")
            break
    target_key = None
    for l in logs:
        if l["transactionHash"].lower() == target_tx.lower() and int(l["logIndex"], 16) == target_log:
            target_key = _order(l)
    if target_key is None:
        out["review"].append("transfer log not found among the same-block logs")
        return out
    tx_index = target_key[0]
    earlier = [l for l in logs if _order(l) < target_key]
    later = [l for l in logs if _order(l) > target_key]
    earlier_tx = [l for l in earlier if int(l["transactionIndex"], 16) < tx_index]

    # Ownership immediately before the transfer.
    owner = obs_work["owner_before"]
    chain_ok = True
    own_earlier = [l for l in earlier if l["topics"][0] == TOPIC_OWNERSHIP]
    for l in own_earlier:
        if topic_addr(l["topics"][1]) != owner:
            chain_ok = False
        owner = topic_addr(l["topics"][2])
    out["owner_immediately_before"] = owner
    out["same_block_ownership_changes_before"] = len(own_earlier)

    # Ownership immediately after the transfer, checked back from the end-of-block read.
    own_later = [l for l in later if l["topics"][0] == TOPIC_OWNERSHIP]
    out["same_block_ownership_changes_after"] = len(own_later)
    if own_later:
        if topic_addr(own_later[0]["topics"][1]) != obs_work.get("_recipient"):
            chain_ok = False
        for a, b in zip(own_later, own_later[1:]):
            if topic_addr(b["topics"][1]) != topic_addr(a["topics"][2]):
                chain_ok = False
        owner_after = topic_addr(own_later[0]["topics"][1])
        if topic_addr(own_later[-1]["topics"][2]) != obs_work["owner_at_receipt"]:
            chain_ok = False
    else:
        owner_after = obs_work["owner_at_receipt"]
    out["owner_immediately_after"] = owner_after
    if not chain_ok:
        out["review"].append("same-block ownership log sequence does not chain consistently")

    # Listing at the start of the receipt transaction.
    if "offer_before" not in obs_work:
        out["review"].append("listing state at the end of the previous block not recorded")
        listed = None
    else:
        listed = obs_work["offer_before"]["active"]
        for l in earlier_tx:
            t = l["topics"][0]
            if t == TOPIC_LISTED:
                listed = True
            elif t in (TOPIC_CANCEL, TOPIC_SALE):
                listed = False
    out["listed_before_transfer"] = listed
    out["sale_canceled_logs_in_receipt"] = [
        int(l["logIndex"], 16) for l in logs
        if l["transactionHash"].lower() == target_tx.lower() and l["topics"][0] == TOPIC_CANCEL
    ]
    return out


def check_receipt(bundle, work, obs, family_member=True, expected_recipient=None, expected_sender=None,
                  block_logs=None):
    """Classify one receipt for one work. Returns dict with decision and reasons."""
    receipt, tx, work = bundle["receipt"], bundle["tx"], work.lower()
    reasons, review = [], []
    if not family_member:
        reasons.append("emitting contract is not a verified member of the family")
    if receipt["status"] != "0x1" or receipt["transactionHash"] != tx["hash"]:
        reasons.append("failed transaction or mismatched receipt")
    if receipt["blockHash"] != obs["block_hash"] or not obs["canonical"]:
        reasons.append("receipt block hash is not canonical")
    if not obs["finalized_reference"]["receipt_block_at_or_below_finalized"]:
        reasons.append("receipt block is not finalized")

    logs = [l for l in receipt["logs"] if l["address"].lower() == work]
    own = [l for l in logs if l["topics"][0] == TOPIC_OWNERSHIP]
    sales = [l for l in logs if l["topics"][0] == TOPIC_SALE]
    cancels = [l for l in logs if l["topics"][0] == TOPIC_CANCEL]
    if len(own) != 1:
        reasons.append(f"expected one OwnershipTransferred from the work, found {len(own)}")
    if sales:
        reasons.append("SaleCompleted emitted by the work at log " + ", ".join(str(int(l["logIndex"], 16)) for l in sales))
    previous = topic_addr(own[0]["topics"][1]) if own else None
    recipient = topic_addr(own[0]["topics"][2]) if own else None

    path, calls, notes = call_path(tx, work)
    review += [n for n in notes if "other contracts" in n]
    reasons += [n for n in notes if "other contracts" not in n]
    if path == "unsupported":
        reasons.append("call path to the work not established")
    transfers = [c for c in calls if selector_of(c["data"]) == SEL_TRANSFER]
    buys = [c for c in calls if selector_of(c["data"]) == SEL_BUY]
    if buys:
        reasons.append("buyNow call to the work in the transaction")
    if path != "unsupported":
        if len(transfers) != 1:
            reasons.append(f"expected one transferOwnership call to the work, found {len(transfers)}")
        else:
            c = transfers[0]
            if c["value"] != 0:
                reasons.append("transferOwnership call carried ETH")
            arg = "0x" + c["data"][16:36].hex() if len(c["data"]) >= 36 else None
            if recipient and arg != recipient:
                reasons.append("transferOwnership argument differs from event recipient")
            if path == "direct" and previous and tx["from"].lower() != previous:
                reasons.append("direct caller is not the previous owner")
    if int(tx["value"], 16) != 0 and (tx["to"] or "").lower() == work:
        reasons.append("transaction sent ETH to the work")

    timing = {}
    w = obs["works"].get(work)
    if w is None:
        reasons.append("no recorded owner observations for the work")
    else:
        if len(own) == 1:
            ww = dict(w, _recipient=recipient, _block_hash=obs["block_hash"])
            timing = same_block_state(work, receipt["transactionHash"], int(own[0]["logIndex"], 16), ww, block_logs)
            reasons += timing["problems"]
            review += timing["review"]
            before = timing.get("owner_immediately_before", w["owner_before"])
            after = timing.get("owner_immediately_after", w["owner_at_receipt"])
        else:
            before, after = w["owner_before"], w["owner_at_receipt"]
            review.append("transaction-level ownership not derived because the receipt has no single transfer log")
        if previous and before != previous:
            reasons.append("owner immediately before the transfer differs from event previous owner")
        if recipient and after != recipient:
            reasons.append("owner immediately after the transfer differs from event recipient")
        if recipient and w["owner_at_finalized"] != recipient:
            review.append("owner at the later custody observation differs from receipt recipient")
        listed = timing.get("listed_before_transfer")
        if listed and not sales:
            reasons.append("work listed for sale before the transfer; listings must be cancelled before transfer instructions")
        if cancels and not sales:
            if listed:
                reasons.append("SaleCanceled emitted by the work in the receipt at log "
                               + ", ".join(str(int(l["logIndex"], 16)) for l in cancels))
            else:
                review.append("SaleCanceled emitted by the work in the receipt although it was not listed before the transfer")
        if w["offer_at_receipt"]["active"]:
            review.append("work listed for sale at the end of the receipt block")
        if w["offer_at_finalized"]["active"]:
            review.append("work listed for sale at the later custody observation")
    if expected_recipient and recipient != expected_recipient.lower():
        reasons.append("recipient differs from the approved receiving Safe")
    if expected_sender and previous != expected_sender.lower():
        reasons.append("previous owner differs from the approved donor")

    other_moves = []
    for l in receipt["logs"]:
        if l["address"].lower() == work or not l["topics"]:
            continue
        if l["topics"][0] in (TOPIC_ERC_TRANSFER, TOPIC_1155_SINGLE, TOPIC_1155_BATCH):
            other_moves.append({"log": int(l["logIndex"], 16), "contract": l["address"].lower()})
    if other_moves:
        review.append(f"{len(other_moves)} asset transfer log(s) from other contracts in the same receipt")

    decision = "reject" if reasons else ("review" if review else "accept_as_transfer")
    return {
        "transaction": receipt["transactionHash"],
        "work": work,
        "key": PREFIX + work,
        "call_path": path,
        "ownership_logs": [int(l["logIndex"], 16) for l in own],
        "sale_logs": [int(l["logIndex"], 16) for l in sales],
        "sale_canceled_logs": [int(l["logIndex"], 16) for l in cancels],
        "previous_owner": previous,
        "recipient": recipient,
        "owner_immediately_before": timing.get("owner_immediately_before"),
        "owner_immediately_after": timing.get("owner_immediately_after"),
        "same_block_ownership_changes_before": timing.get("same_block_ownership_changes_before"),
        "same_block_ownership_changes_after": timing.get("same_block_ownership_changes_after"),
        "listed_before_transfer": timing.get("listed_before_transfer"),
        "other_asset_logs": other_moves,
        "reasons": reasons,
        "review": review,
        "decision": decision,
    }
