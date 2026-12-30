// SPDX-License-Identifier: MIT
// Copyright Han, 2026
pragma solidity 0.8.38;

//
//  ███████╗ █████╗  ██████╗███████╗
//  ██╔════╝██╔══██╗██╔════╝██╔════╝
//  █████╗  ███████║██║     █████╗
//  ██╔══╝  ██╔══██║██║     ██╔══╝
//  ██║     ██║  ██║╚██████╗███████╗
//  ╚═╝     ╚═╝  ╚═╝ ╚═════╝╚══════╝
//
//  One of 512 sovereign contracts containing a seed, an inference
//  engine, and a self-contained marketplace, dreaming from the frozen
//  mind that created it.

//  ■ ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
//  Face
//  ■ ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

interface IFaceToFace {
    function dreamSpace() external view returns (uint256 median, uint256 spread);
    function firstLayer() external view returns (bytes memory);
    function secondLayer(uint256 mask) external view returns (bytes memory);
}

contract Face {
    // ━━━━━━━━━━━━━━━━━ Events
    event FaceCreated(address indexed creator, uint256 seed);
    event OwnershipTransferred(address indexed oldOwner, address indexed newOwner);
    event ListedForSale(uint256 value, address indexed fromAddress);
    event SaleCanceled(address indexed fromAddress);
    event SaleCompleted(uint256 value, address indexed fromAddress, address indexed toAddress);
    event Withdrawn(address indexed wallet, uint256 amount);

    // ━━━━━━━━━━━━━━━━━ Errors
    error NotOwner();
    error TransferFailed();
    error InsufficientFunds();
    error NotForSale();
    error NullAddress();

    // ━━━━━━━━━━━━━━━━━ Constants
    // The network, exactly as the mind's (the notes above FaceToFace, in FaceToFace.sol, tell how it works)
    uint256 private constant HIDDEN = 127;              // hidden units; row 127 of the second layer is the bias row
    uint256 private constant HIDDEN_SHIFT = 6;          // a unit's strength is its score divided by 64
    uint256 private constant BIAS_VOICE = 64;           // the bias row always speaks, with this voice
    uint256 private constant SPEAKERS = 12;             // the strongest units that speak
    uint256 private constant DREAM_REACH = 32;          // how far a dream strays from the median, with the spread
    uint256 private constant LEVELS = 10;               // tones 0 (the paper) to 9 (the darkest ink)
    uint256 private constant TONE_SHIFT = 10;           // one tone is 1,024 in a cell's sum
    uint256 private constant BIAS_INPUT = 0xc0;         // a memory's last byte: the fixed input 64, the bias
    uint256 private constant FIRST_LAYER_BYTES = 4064;  // 127 rows of 32 weights
    uint256 private constant FIRST_LAYER_ANSWER = 4128; // firstLayer()'s reply: offset, length, 4,064 bytes
    uint256 private constant CENTRE = 524288;           // 32 x 128 x 128: undoes the offset of 128 in both factors
    uint256 private constant SPEAKER_BYTES = 96;        // a speaker: its second layer row, its voice, its unit
    // Eight 32 bit lanes in one word: one multiplication adds eight products
    uint256 private constant LANE_LOW_BYTE = 0x000000ff000000ff000000ff000000ff000000ff000000ff000000ff000000ff;
    uint256 private constant SWAP_32 = 0x00000000ffffffff00000000ffffffff00000000ffffffff00000000ffffffff;
    uint256 private constant SWAP_64 = 0x0000000000000000ffffffffffffffff0000000000000000ffffffffffffffff;
    uint256 private constant LANE_ONES = 0x0000000100000001000000010000000100000001000000010000000100000001;
    uint256 private constant LANE_SIGN = 0x8000000080000000800000008000000080000000800000008000000080000000;
    // Where the dream works in memory
    uint256 private constant MEM_FIRST_ROW_SUMS = 4096;
    uint256 private constant MEM_TOP_UNITS = 8192;
    uint256 private constant MEM_TOP_STRENGTHS = 8576;
    uint256 private constant MEM_SPEAKERS = 8960;
    uint256 private constant MEM_SUMS = 10208;
    uint256 private constant MEM_END = 14304;

    // ━━━━━━━━━━━━━━━━━ Structs
    struct Offer {
        bool active;
        uint256 value;
    }

    // ━━━━━━━━━━━━━━━━━ State
    uint256 public immutable seed;
    address public immutable parent;
    address public owner;

    Offer public currentOffer;
    mapping(address => uint256) public pendingWithdrawals;

    // ━━━━━━━━━━━━━━━━━ Modifiers
    modifier onlyOwner() {
        if (owner != msg.sender) revert NotOwner();
        _;
    }

    // ━━━━━━━━━━━━━━━━━ Constructor
    constructor(uint256 _seed, address _owner) {
        if (_owner == address(0)) revert NullAddress();
        seed = _seed;
        parent = msg.sender;
        owner = _owner;
        emit FaceCreated(_owner, _seed);
    }

    // ━━━━━━━━━━━━━━━━━ View
    function name() public pure returns (string memory) {
        return "Face";
    }

    function symbol() public pure returns (string memory) {
        return "F";
    }

    // ━━━━━━━━━━━━━━━━━ Artwork
    /// @notice the face this contract dreams: 1,024 grays, row by row, white paper (255) to the darkest ink (38)
    function face() public view returns (bytes memory pixels) {
        pixels = _dream();
        // tone t becomes the gray 255 - 217 t / 9
        assembly ("memory-safe") {
            let p := add(pixels, 32)
            for { let i := 0 } lt(i, 1024) { i := add(i, 1) } {
                mstore8(add(p, i), sub(255, div(mul(217, byte(0, mload(add(p, i)))), 9)))
            }
        }
    }

    /// @notice the face as a page that draws itself
    function faceHTML() public view returns (string memory) {
        bytes memory px = face();

        bytes memory pre = '<!DOCTYPE html><html><head><meta charset="utf-8"><title>Face</title></head><body style="background:#fff;display:flex;justify-content:center;align-items:center;height:100vh;margin:0"><canvas id="c" width="32" height="32" style="image-rendering:pixelated;width:min(20vw,20vh);height:min(20vw,20vh)"></canvas><script>var h="';
        bytes memory post = '",x=document.getElementById("c").getContext("2d"),g=x.createImageData(32,32),d=g.data,i,v;for(i=0;i<1024;i++)v=parseInt(h.substr(i*2,2),16),d[i*4]=d[i*4+1]=d[i*4+2]=v,d[i*4+3]=255;x.putImageData(g,0,0)</script></body></html>';

        bytes memory result = new bytes(pre.length + 2048 + post.length);

        assembly ("memory-safe") {
            let dst := add(result, 32)
            mcopy(dst, add(pre, 32), mload(pre))
            dst := add(dst, mload(pre))
            // each gray as two hex digits, from the alphabet 0123456789abcdef
            let hx := 0x3031323334353637383961626364656600000000000000000000000000000000
            let p := add(px, 32)
            for { let i := 0 } lt(i, 1024) { i := add(i, 1) } {
                let g := byte(0, mload(add(p, i)))
                mstore8(dst, byte(shr(4, g), hx))
                mstore8(add(dst, 1), byte(and(g, 0x0f), hx))
                dst := add(dst, 2)
            }
            mcopy(dst, add(post, 32), mload(post))
        }
        return string(result);
    }

    // ━━━━━━━━━━━━━━━━━ Dream
    // A memory that never existed: each of its 31 numbers is the frozen median plus a bell shaped noise (four random
    // bytes added, centred on 510, from keccak(seed, 0, k): the first attempt) times the spread there, divided by 100
    // (DREAM_REACH / 3,200, rounded toward zero), kept within -127 and +127
    function _seedMemory(uint256 median, uint256 spread) internal view returns (uint256 memoryWord) {
        bytes32 r0 = keccak256(abi.encode(seed, uint256(0), uint256(0)));
        bytes32 r1 = keccak256(abi.encode(seed, uint256(0), uint256(1)));
        bytes32 r2 = keccak256(abi.encode(seed, uint256(0), uint256(2)));
        bytes32 r3 = keccak256(abi.encode(seed, uint256(0), uint256(3)));
        memoryWord = BIAS_INPUT;
        for (uint256 i = 0; i < 31; i++) {
            int256 noise = int256(uint256(uint8(r0[i])) + uint8(r1[i]) + uint8(r2[i]) + uint8(r3[i])) - 510;
            int256 width = int256(uint256(uint8(bytes32(spread)[i])));
            int256 value = int256(uint256(uint8(bytes32(median)[i]))) - 128 + (noise * width * int256(DREAM_REACH)) / 3200;
            if (value > 127) value = 127;
            if (value < -127) value = -127;
            memoryWord |= uint256(value + 128) << (248 - 8 * i);
        }
    }

    // The mind's drawing, read from the frozen mind (its first layer whole, then only the second layer rows that speak)
    function _dream() internal view returns (bytes memory tones) {
        (uint256 median, uint256 spread) = IFaceToFace(parent).dreamSpace();
        address mindAddress = parent;
        uint256 memoryWord = _seedMemory(median, spread);
        bytes4 firstLayerSelector = IFaceToFace.firstLayer.selector;
        uint256 mem;
        uint256 mask;
        uint256 speaking;
        assembly ("memory-safe") {
            // the lanes of a word in the opposite order: a lane by lane product then sums to a dot product
            function reverseLanes(x) -> r {
                x := or(shl(128, x), shr(128, x))
                x := or(shl(64, and(x, SWAP_64)), and(shr(64, x), SWAP_64))
                r := or(shl(32, and(x, SWAP_32)), and(shr(32, x), SWAP_32))
            }
            mem := mload(0x40)
            mstore(0x40, add(mem, MEM_END))
            // the first layer, straight from the mind
            mstore(0, firstLayerSelector)
            if iszero(staticcall(gas(), mindAddress, 0, 4, 0, 0)) {
                returndatacopy(mem, 0, returndatasize())
                revert(mem, returndatasize())
            }
            if iszero(eq(returndatasize(), FIRST_LAYER_ANSWER)) { revert(0, 0) }
            returndatacopy(mem, 64, FIRST_LAYER_BYTES)
            // each row's sum, to undo the offset of 128 in its weights
            for { let j := 0 } lt(j, HIDDEN) { j := add(j, 1) } {
                let w := mload(add(mem, shl(5, j)))
                let s := add(shr(224, mul(and(w, LANE_LOW_BYTE), LANE_ONES)), shr(224, mul(and(shr(8, w), LANE_LOW_BYTE), LANE_ONES)))
                s := add(s, add(shr(224, mul(and(shr(16, w), LANE_LOW_BYTE), LANE_ONES)), shr(224, mul(and(shr(24, w), LANE_LOW_BYTE), LANE_ONES))))
                mstore(add(add(mem, MEM_FIRST_ROW_SUMS), shl(5, j)), s)
            }
            // every unit's strength: its row of weights times the memory, the offsets undone, divided by 64; the 12
            // strongest, in order (ties go to the lower unit)
            let x0 := reverseLanes(and(memoryWord, LANE_LOW_BYTE))
            let x1 := reverseLanes(and(shr(8, memoryWord), LANE_LOW_BYTE))
            let x2 := reverseLanes(and(shr(16, memoryWord), LANE_LOW_BYTE))
            let x3 := reverseLanes(and(shr(24, memoryWord), LANE_LOW_BYTE))
            let memorySum := add(shr(224, mul(and(memoryWord, LANE_LOW_BYTE), LANE_ONES)), shr(224, mul(and(shr(8, memoryWord), LANE_LOW_BYTE), LANE_ONES)))
            memorySum := add(memorySum, add(shr(224, mul(and(shr(16, memoryWord), LANE_LOW_BYTE), LANE_ONES)), shr(224, mul(and(shr(24, memoryWord), LANE_LOW_BYTE), LANE_ONES))))
            let base := sub(CENTRE, shl(7, memorySum))
            let found := 0
            let topUnits := add(mem, MEM_TOP_UNITS)
            let topStrengths := add(mem, MEM_TOP_STRENGTHS)
            for { let j := 0 } lt(j, HIDDEN) { j := add(j, 1) } {
                let w := mload(add(mem, shl(5, j)))
                let dot := add(shr(224, mul(and(w, LANE_LOW_BYTE), x0)), shr(224, mul(and(shr(8, w), LANE_LOW_BYTE), x1)))
                dot := add(dot, add(shr(224, mul(and(shr(16, w), LANE_LOW_BYTE), x2)), shr(224, mul(and(shr(24, w), LANE_LOW_BYTE), x3))))
                let acc := sub(add(dot, base), shl(7, mload(add(add(mem, MEM_FIRST_ROW_SUMS), shl(5, j)))))
                let strength := sar(HIDDEN_SHIFT, acc)
                let pos := found
                if lt(found, SPEAKERS) { found := add(found, 1) }
                if eq(pos, SPEAKERS) {
                    if iszero(sgt(strength, mload(add(topStrengths, shl(5, sub(SPEAKERS, 1)))))) { continue }
                    pos := sub(SPEAKERS, 1)
                }
                for { } gt(pos, 0) { pos := sub(pos, 1) } {
                    let before := mload(add(topStrengths, shl(5, sub(pos, 1))))
                    if iszero(sgt(strength, before)) { break }
                    mstore(add(topStrengths, shl(5, pos)), before)
                    mstore(add(topUnits, shl(5, pos)), mload(add(topUnits, shl(5, sub(pos, 1)))))
                }
                mstore(add(topStrengths, shl(5, pos)), strength)
                mstore(add(topUnits, shl(5, pos)), j)
            }
            // the speakers: of the 12, those with a positive strength, their voice the strength (at most 127), and the
            // bias row last; the mask names their second layer rows
            let list := add(mem, MEM_SPEAKERS)
            for { let e := 0 } lt(e, found) { e := add(e, 1) } {
                let strength := mload(add(topStrengths, shl(5, e)))
                if sgt(strength, 0) {
                    let voice := strength
                    if sgt(voice, 127) { voice := 127 }
                    let speaker := add(list, mul(speaking, SPEAKER_BYTES))
                    mstore(add(speaker, 32), voice)
                    let j := mload(add(topUnits, shl(5, e)))
                    mstore(add(speaker, 64), j)
                    mask := or(mask, shl(j, 1))
                    speaking := add(speaking, 1)
                }
            }
            {
                let speaker := add(list, mul(speaking, SPEAKER_BYTES))
                mstore(add(speaker, 32), BIAS_VOICE)
                mstore(add(speaker, 64), HIDDEN)
                mask := or(mask, shl(HIDDEN, 1))
                speaking := add(speaking, 1)
            }
        }
        bytes memory rows = IFaceToFace(parent).secondLayer(mask);
        tones = new bytes(1024);
        assembly ("memory-safe") {
            // each speaker's row among the rows read (they come in the order of their units), and all the voices
            let list := add(mem, MEM_SPEAKERS)
            let listEnd := add(list, mul(speaking, SPEAKER_BYTES))
            let voices := 0
            for { let speaker := list } lt(speaker, listEnd) { speaker := add(speaker, SPEAKER_BYTES) } {
                let j := mload(add(speaker, 64))
                let below := and(mask, sub(shl(j, 1), 1))
                let k := 0
                for { } below { below := and(below, sub(below, 1)) } { k := add(k, 1) }
                mstore(speaker, add(add(rows, 32), shl(10, k)))
                voices := add(voices, mload(add(speaker, 32)))
            }
            // every cell's sum: each speaker's weight for it times the speaker's voice
            let sums := add(mem, MEM_SUMS)
            for { let b := 0 } lt(b, 32) { b := add(b, 1) } {
                let a0 := 0
                let a1 := 0
                let a2 := 0
                let a3 := 0
                let at := shl(5, b)
                for { let speaker := list } lt(speaker, listEnd) { speaker := add(speaker, SPEAKER_BYTES) } {
                    let s := mload(add(mload(speaker), at))
                    let voice := mload(add(speaker, 32))
                    a0 := add(a0, mul(voice, and(s, LANE_LOW_BYTE)))
                    a1 := add(a1, mul(voice, and(shr(8, s), LANE_LOW_BYTE)))
                    a2 := add(a2, mul(voice, and(shr(16, s), LANE_LOW_BYTE)))
                    a3 := add(a3, mul(voice, and(shr(24, s), LANE_LOW_BYTE)))
                }
                let q := add(sums, shl(7, b))
                mstore(q, a0)
                mstore(add(q, 32), a1)
                mstore(add(q, 64), a2)
                mstore(add(q, 96), a3)
            }
            // every cell's tone: its sum (the offset undone) divided by 1,024, rounded half up, 0 to 9
            let lift := shl(7, voices)
            let half := shl(sub(TONE_SHIFT, 1), 1)
            let out := add(tones, 32)
            for { let b := 0 } lt(b, 32) { b := add(b, 1) } {
                let toneWord := 0
                for { let q := 0 } lt(q, 4) { q := add(q, 1) } {
                    let a := add(mload(add(sums, add(shl(7, b), shl(5, q)))), LANE_SIGN)
                    let c := 0
                    for { let k := 1 } lt(k, LEVELS) { k := add(k, 1) } {
                        c := add(c, shr(31, and(sub(a, mul(add(sub(shl(TONE_SHIFT, k), half), lift), LANE_ONES)), LANE_SIGN)))
                    }
                    toneWord := or(toneWord, shl(shl(3, q), c))
                }
                mstore(add(out, shl(5, b)), toneWord)
            }
        }
    }

    // ━━━━━━━━━━━━━━━━━ Marketplace
    // As Artificial After All's: the owner gives, lists and delists; anyone buys at the listed price; the seller
    // withdraws
    function transferOwnership(address newOwner) public onlyOwner {
        if (newOwner == address(0)) revert NullAddress();
        if (currentOffer.active) {
            currentOffer = Offer({active: false, value: 0});
            emit SaleCanceled(msg.sender);
        }
        _transferOwnership(newOwner);
    }

    function listForSale(uint256 salePriceInWei) public onlyOwner {
        currentOffer = Offer({active: true, value: salePriceInWei});
        emit ListedForSale(salePriceInWei, msg.sender);
    }

    function cancelFromSale() public onlyOwner {
        currentOffer = Offer({active: false, value: 0});
        emit SaleCanceled(msg.sender);
    }

    function buyNow() public payable {
        if (!currentOffer.active) revert NotForSale();
        if (msg.value != currentOffer.value) revert InsufficientFunds();

        currentOffer = Offer({active: false, value: 0});
        pendingWithdrawals[owner] += msg.value;

        emit SaleCompleted(msg.value, owner, msg.sender);
        _transferOwnership(msg.sender);
    }

    function withdraw() public {
        uint256 amount = pendingWithdrawals[msg.sender];
        pendingWithdrawals[msg.sender] = 0;

        (bool success,) = msg.sender.call{value: amount}("");
        if (!success) revert TransferFailed();
        emit Withdrawn(msg.sender, amount);
    }

    function _transferOwnership(address newOwner) internal {
        address oldOwner = owner;
        owner = newOwner;
        emit OwnershipTransferred(oldOwner, newOwner);
    }
}
