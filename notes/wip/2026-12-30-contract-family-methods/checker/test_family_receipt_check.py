"""Offline tests for the draft contract-family receipt checker, v0.2. Not audited.

Retained mainnet receipts are in fixtures/. Tests named synthetic_* modify copies of those
receipts, observations or same-block logs. Synthetic inputs are labelled as such and are not
mainnet evidence.
"""

import json
import unittest
from copy import deepcopy
from pathlib import Path

from family_receipt_check import (check_receipt, TOPIC_OWNERSHIP, TOPIC_LISTED, TOPIC_CANCEL,
                                  TOPIC_SALE)

HERE = Path(__file__).resolve().parent
EVID = HERE.parent / "evidence"
OBS = {o["fixture"]: o for o in json.loads((EVID / "receipt_observations.json").read_text())}
BLOCK_LOGS = {o["fixture"]: o["logs"] for o in json.loads((EVID / "block_logs" / "same_block_work_logs.json").read_text())}


def load(family, name):
    bundle = json.loads((HERE / "fixtures" / family / name).read_text())
    works = sorted({l["address"].lower() for l in bundle["receipt"]["logs"]
                    if l["topics"] and l["topics"][0] == TOPIC_OWNERSHIP})
    assert len(works) == 1, works
    return bundle, works[0], OBS[name], BLOCK_LOGS[name]


def run(family, name, bundle=None, obs=None, block_logs="default", **kw):
    b, work, o, bl = load(family, name)
    return check_receipt(bundle or b, work, obs or o, block_logs=bl if block_logs == "default" else block_logs, **kw)


def pad(addr):
    return "0x" + "0" * 24 + addr[2:].lower()


def synthetic_log(template, tx_index, log_index, topic0, frm=None, to=None, tx_hash=None):
    l = deepcopy(template)
    l["transactionIndex"] = hex(tx_index)
    l["logIndex"] = hex(log_index)
    l["topics"] = [topic0] + ([pad(frm), pad(to)] if frm else [])
    l["transactionHash"] = tx_hash or ("0x" + f"{tx_index:02x}" * 32)
    return l


DIRECT = ("face-to-face", "direct-transfer-0xbba9a230.json")


class FaceToFaceExamples(unittest.TestCase):
    def test_direct_transfer_accepted(self):
        r = run(*DIRECT)
        self.assertEqual((r["call_path"], r["decision"]), ("direct", "accept_as_transfer"))
        self.assertEqual(r["owner_immediately_before"], r["previous_owner"])
        self.assertEqual(r["owner_immediately_after"], r["recipient"])
        self.assertEqual((r["same_block_ownership_changes_before"], r["same_block_ownership_changes_after"]), (0, 0))

    def test_delegation_manager_transfer_accepted(self):
        r = run("face-to-face", "face-439-batched-transfer-0x4c505d49.json")
        self.assertEqual((r["call_path"], r["decision"]), ("delegation_manager", "accept_as_transfer"))
        self.assertEqual(r["recipient"], "0x5078d1e25a84a3aa133c9c5de5c46c84384ddd93")

    def test_0041_buy_now_sale_rejected(self):
        r = run("face-to-face", "face-0041-sale-0x60cdc00c.json")
        self.assertEqual(r["decision"], "reject")
        self.assertEqual(r["sale_logs"], [187])
        self.assertEqual(r["ownership_logs"], [188])
        self.assertTrue(r["listed_before_transfer"])

    def test_delegated_buy_now_sale_rejected(self):
        r = run("face-to-face", "delegated-buynow-sale-0x8980fccb.json")
        self.assertEqual((r["call_path"], r["decision"]), ("delegation_manager", "reject"))
        self.assertEqual(r["sale_logs"], [191])


class ArtificialAfterAllExamples(unittest.TestCase):
    def test_direct_transfers_accepted(self):
        for name in ("aaa_direct_transfer-0x0544e355.json", "aaa_direct_transfer-0x12464e1d.json"):
            r = run("artificial-after-all", name)
            self.assertEqual((r["call_path"], r["decision"]), ("direct", "accept_as_transfer"), name)

    def test_direct_transfer_later_moved_goes_to_review(self):
        r = run("artificial-after-all", "aaa_direct_transfer-0x06263cae.json")
        self.assertEqual(r["decision"], "review")
        self.assertIn("owner at the later custody observation differs from receipt recipient", r["review"])

    def test_delegation_manager_transfers_accepted(self):
        for name in ("aaa_delegated_transfer-0x23a0990b.json", "aaa_delegated_transfer-0x79d7ced6.json",
                     "aaa_delegated_transfer-0xb65f1d20.json", "aaa_delegated_transfer-0xcb8edb00.json"):
            r = run("artificial-after-all", name)
            self.assertEqual((r["call_path"], r["decision"]), ("delegation_manager", "accept_as_transfer"), name)

    def test_safe_multisend_transfer_with_other_assets_goes_to_review(self):
        r = run("artificial-after-all", "aaa_safe_transfer-0x759636a0.json")
        self.assertEqual((r["call_path"], r["decision"]), ("safe_multisend", "review"))
        self.assertEqual(len(r["other_asset_logs"]), 2)
        self.assertEqual(r["previous_owner"], "0x6b89b5f3083e41e150732de385abf2dca5015d78")

    def test_direct_buy_now_sales_rejected(self):
        for name, log in (("aaa_direct_sale-0x01ec41b8.json", 121), ("aaa_direct_sale-0x0299c690.json", 346),
                          ("aaa_direct_sale-0x029c5d7d.json", 135)):
            r = run("artificial-after-all", name)
            self.assertEqual(r["decision"], "reject", name)
            self.assertEqual(r["sale_logs"], [log], name)


class NegativeMutations(unittest.TestCase):
    """Synthetic mutations of retained receipts."""

    def test_synthetic_unsupported_wrapper_stops(self):
        b, work, obs, bl = load("artificial-after-all", "aaa_safe_transfer-0x759636a0.json")
        b = deepcopy(b)
        inp = b["tx"]["input"]
        b["tx"]["input"] = inp[:10] + "0" * 24 + "11" * 20 + inp[10 + 64:]
        r = run("artificial-after-all", "aaa_safe_transfer-0x759636a0.json", bundle=b)
        self.assertEqual(r["decision"], "reject")
        self.assertEqual(r["call_path"], "unsupported")

    def test_synthetic_non_canonical_block_stops(self):
        b, work, obs, bl = load(*DIRECT)
        self.assertEqual(run(*DIRECT, obs=dict(obs, canonical=False))["decision"], "reject")

    def test_synthetic_not_finalized_stops(self):
        b, work, obs, bl = load(*DIRECT)
        obs = deepcopy(obs)
        obs["finalized_reference"]["receipt_block_at_or_below_finalized"] = False
        self.assertEqual(run(*DIRECT, obs=obs)["decision"], "reject")

    def test_synthetic_failed_transaction_stops(self):
        b, work, obs, bl = load(*DIRECT)
        b = deepcopy(b)
        b["receipt"]["status"] = "0x0"
        self.assertEqual(run(*DIRECT, bundle=b)["decision"], "reject")

    def test_synthetic_non_member_stops(self):
        self.assertEqual(run(*DIRECT, family_member=False)["decision"], "reject")

    def test_synthetic_wrong_expected_recipient_stops(self):
        self.assertEqual(run(*DIRECT, expected_recipient="0x" + "8" * 40)["decision"], "reject")

    def test_synthetic_listed_at_end_of_receipt_block_goes_to_review(self):
        # A listing after the transfer in the same block is an intervening event, reviewed at custody.
        b, work, obs, bl = load(*DIRECT)
        obs = deepcopy(obs)
        obs["works"][work]["offer_at_receipt"]["active"] = True
        r = run(*DIRECT, obs=obs)
        self.assertEqual(r["decision"], "review")
        self.assertIn("work listed for sale at the end of the receipt block", r["review"])


class TransactionLevelOwnership(unittest.TestCase):
    """Synthetic same-block ownership changes around the retained direct transfer."""

    def setUp(self):
        self.b, self.work, self.obs, self.bl = load(*DIRECT)
        self.target = self.bl[0]
        self.tx_index = int(self.target["transactionIndex"], 16)
        self.log_index = int(self.target["logIndex"], 16)
        self.prev = self.obs["works"][self.work]["owner_before"]

    def test_retained_examples_have_no_other_same_block_ownership_change(self):
        for name, logs in BLOCK_LOGS.items():
            owns = [l for l in logs if l["topics"][0] == TOPIC_OWNERSHIP]
            self.assertEqual(len(owns), 1, name)

    def test_synthetic_earlier_same_block_change_is_derived_from_logs(self):
        # Block-before owner is someone else; an earlier transaction in the block moved the work to prev.
        other = "0x" + "7" * 40
        obs = deepcopy(self.obs)
        obs["works"][self.work]["owner_before"] = other
        earlier = synthetic_log(self.target, self.tx_index - 1, self.log_index - 1, TOPIC_OWNERSHIP, other, self.prev)
        r = run(*DIRECT, obs=obs, block_logs=[earlier] + self.bl)
        self.assertEqual(r["owner_immediately_before"], self.prev)
        self.assertEqual(r["same_block_ownership_changes_before"], 1)
        self.assertEqual(r["decision"], "accept_as_transfer")

    def test_synthetic_earlier_same_block_change_not_matching_event_is_rejected(self):
        other = "0x" + "7" * 40
        earlier = synthetic_log(self.target, self.tx_index - 1, self.log_index - 1, TOPIC_OWNERSHIP, self.prev, other)
        r = run(*DIRECT, block_logs=[earlier] + self.bl)
        self.assertEqual(r["decision"], "reject")
        self.assertIn("owner immediately before the transfer differs from event previous owner", r["reasons"])

    def test_synthetic_later_same_block_change_uses_log_sequence(self):
        # The work leaves the recipient later in the same block; the end-of-block read shows the later owner.
        later_owner = "0x" + "6" * 40
        recipient = run(*DIRECT)["recipient"]
        obs = deepcopy(self.obs)
        obs["works"][self.work]["owner_at_receipt"] = later_owner
        later = synthetic_log(self.target, self.tx_index + 1, self.log_index + 1, TOPIC_OWNERSHIP, recipient, later_owner)
        r = run(*DIRECT, obs=obs, block_logs=self.bl + [later])
        self.assertEqual(r["owner_immediately_after"], recipient)
        self.assertEqual(r["same_block_ownership_changes_after"], 1)
        self.assertEqual(r["decision"], "accept_as_transfer")

    def test_synthetic_inconsistent_log_sequence_goes_to_review(self):
        other = "0x" + "7" * 40
        stranger = "0x" + "5" * 40
        earlier = synthetic_log(self.target, self.tx_index - 1, self.log_index - 1, TOPIC_OWNERSHIP, stranger, self.prev)
        r = run(*DIRECT, block_logs=[earlier] + self.bl)
        self.assertEqual(r["decision"], "review")
        self.assertIn("same-block ownership log sequence does not chain consistently", r["review"])

    def test_synthetic_missing_same_block_logs_goes_to_review(self):
        r = run(*DIRECT, block_logs=None)
        self.assertEqual(r["decision"], "review")
        self.assertIn("same-block logs of the work not recorded", r["review"])

    def test_synthetic_block_before_owner_mismatch_without_intervening_logs_is_rejected(self):
        obs = deepcopy(self.obs)
        obs["works"][self.work]["owner_before"] = "0x" + "9" * 40
        self.assertEqual(run(*DIRECT, obs=obs)["decision"], "reject")


class ListingBeforeTransfer(unittest.TestCase):
    """Synthetic listing states around the retained direct transfer."""

    def setUp(self):
        self.b, self.work, self.obs, self.bl = load(*DIRECT)
        self.target = self.bl[0]
        self.tx_index = int(self.target["transactionIndex"], 16)
        self.log_index = int(self.target["logIndex"], 16)

    def with_receipt_cancel(self):
        b = deepcopy(self.b)
        cancel = synthetic_log(self.target, self.tx_index, self.log_index - 1, TOPIC_CANCEL,
                               tx_hash=self.target["transactionHash"])
        cancel["topics"] = [TOPIC_CANCEL, pad(self.obs["works"][self.work]["owner_before"])]
        b["receipt"]["logs"].insert(0, cancel)
        return b, self.bl + [cancel]

    def test_synthetic_listed_at_previous_block_end_is_rejected(self):
        obs = deepcopy(self.obs)
        obs["works"][self.work]["offer_before"]["active"] = True
        b, bl = self.with_receipt_cancel()
        r = run(*DIRECT, bundle=b, obs=obs, block_logs=bl)
        self.assertEqual(r["decision"], "reject")
        self.assertTrue(r["listed_before_transfer"])
        self.assertEqual(len(r["sale_canceled_logs"]), 1)

    def test_synthetic_listed_earlier_in_same_block_is_rejected(self):
        listed = synthetic_log(self.target, self.tx_index - 1, self.log_index - 1, TOPIC_LISTED)
        listed["topics"] = [TOPIC_LISTED, pad(self.obs["works"][self.work]["owner_before"])]
        r = run(*DIRECT, block_logs=[listed] + self.bl)
        self.assertEqual(r["decision"], "reject")
        self.assertTrue(r["listed_before_transfer"])

    def test_synthetic_listed_then_cancelled_earlier_in_same_block_is_accepted(self):
        listed = synthetic_log(self.target, self.tx_index - 2, self.log_index - 2, TOPIC_LISTED)
        listed["topics"] = [TOPIC_LISTED, pad(self.obs["works"][self.work]["owner_before"])]
        cancel = synthetic_log(self.target, self.tx_index - 1, self.log_index - 1, TOPIC_CANCEL)
        cancel["topics"] = [TOPIC_CANCEL, pad(self.obs["works"][self.work]["owner_before"])]
        r = run(*DIRECT, block_logs=[listed, cancel] + self.bl)
        self.assertFalse(r["listed_before_transfer"])
        self.assertEqual(r["decision"], "accept_as_transfer")

    def test_synthetic_cancel_in_same_transaction_while_listed_is_rejected(self):
        # The listing is cancelled inside the transfer transaction itself, not before instructions.
        obs = deepcopy(self.obs)
        obs["works"][self.work]["offer_before"]["active"] = True
        b, bl = self.with_receipt_cancel()
        r = run(*DIRECT, bundle=b, obs=obs, block_logs=bl)
        self.assertEqual(r["decision"], "reject")

    def test_synthetic_cancel_in_receipt_without_prior_listing_goes_to_review(self):
        b, bl = self.with_receipt_cancel()
        r = run(*DIRECT, bundle=b, block_logs=bl)
        self.assertEqual(r["decision"], "review")
        self.assertIn("SaleCanceled emitted by the work in the receipt although it was not listed before the transfer",
                      r["review"])

    def test_synthetic_missing_previous_block_listing_goes_to_review(self):
        obs = deepcopy(self.obs)
        del obs["works"][self.work]["offer_before"]
        r = run(*DIRECT, obs=obs)
        self.assertEqual(r["decision"], "review")


if __name__ == "__main__":
    unittest.main()
