"""Known-answer tests for the pure-Python Ethereum Keccak-256."""
import hashlib
import unittest

import family_receipt_check as f
from keccak256 import keccak256_bytes


EVENTS = [
    ("OwnershipTransferred(address,address)", "TOPIC_OWNERSHIP",
     "0x8be0079c531659141344cd1fd0a4f28419497f9722a3daafe3b4186f6b6457e0"),
    ("SaleCompleted(uint256,address,address)", "TOPIC_SALE",
     "0xdb87be53c711a1eb193f5fffddcfd85425990853a8423fa2bfd4a8620c218ed4"),
    ("ListedForSale(uint256,address)", "TOPIC_LISTED",
     "0x6729b830ed081e6172b87e0d8e439d90728349df01525df42ae9b6bcb644c7f8"),
    ("SaleCanceled(address)", "TOPIC_CANCEL",
     "0xc20427547e54444b0b10677148b73ff5cc05467c7cbcd63809be1f2a007e6920"),
    ("Transfer(address,address,uint256)", "TOPIC_ERC_TRANSFER",
     "0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef"),
    ("TransferSingle(address,address,address,uint256,uint256)", "TOPIC_1155_SINGLE",
     "0xc3d58168c5ae7397731d063d5bbf3d657854427343f4c083240f7aacaa2d0f62"),
    ("TransferBatch(address,address,address,uint256[],uint256[])", "TOPIC_1155_BATCH",
     "0x4a39dc06d4c0dbc64b70af90fd698a233a518aa5d07e595d983b8c0526c8f7fb"),
]

SELECTORS = [
    ("transferOwnership(address)", "SEL_TRANSFER", "0xf2fde38b"),
    ("buyNow()", "SEL_BUY", "0x9c3962f0"),
    ("redeemDelegations(bytes[],bytes32[],bytes[])", "SEL_REDEEM", "0xcef6d209"),
    ("execTransaction(address,uint256,bytes,uint8,uint256,uint256,uint256,address,address,bytes)",
     "SEL_EXEC", "0x6a761202"),
    ("multiSend(bytes)", "SEL_MULTISEND", "0x8d80ff0a"),
]


class Keccak256Tests(unittest.TestCase):
    def test_known_vectors(self):
        self.assertEqual(keccak256_bytes(b"").hex(),
                         "c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470")
        self.assertEqual(keccak256_bytes(b"abc").hex(),
                         "4e03657aea45a94fc7d47ba826c8d667c0d1e6e33a64a036ec44f58fa12d6c45")

    def test_differs_from_sha3_256(self):
        self.assertNotEqual(keccak256_bytes(b""), hashlib.sha3_256(b"").digest())
        self.assertNotEqual(keccak256_bytes(b"abc"), hashlib.sha3_256(b"abc").digest())

    def test_event_topics_from_signatures(self):
        for signature, name, expected in EVENTS:
            with self.subTest(signature=signature):
                self.assertEqual("0x" + keccak256_bytes(signature.encode("ascii")).hex(), expected)
                self.assertEqual(f.keccak256(signature), expected)
                self.assertEqual(getattr(f, name), expected)

    def test_selectors_from_signatures(self):
        for signature, name, expected in SELECTORS:
            with self.subTest(signature=signature):
                self.assertEqual("0x" + keccak256_bytes(signature.encode("ascii")).hex()[:8], expected)
                self.assertEqual(f.keccak256(signature)[:10], expected)
                self.assertEqual(getattr(f, name), expected)

if __name__ == "__main__":
    unittest.main()
