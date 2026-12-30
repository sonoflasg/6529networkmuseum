// SPDX-License-Identifier: MIT
// Copyright Han, 2026
pragma solidity 0.8.38;

//
//  ███████╗ █████╗  ██████╗███████╗    ████████╗ ██████╗
//  ██╔════╝██╔══██╗██╔════╝██╔════╝    ╚══██╔══╝██╔═══██╗
//  █████╗  ███████║██║     █████╗         ██║   ██║   ██║
//  ██╔══╝  ██╔══██║██║     ██╔══╝         ██║   ██║   ██║
//  ██║     ██║  ██║╚██████╗███████╗       ██║   ╚██████╔╝
//  ╚═╝     ╚═╝  ╚═╝ ╚═════╝╚══════╝       ╚═╝    ╚═════╝
//
//  ███████╗ █████╗  ██████╗███████╗
//  ██╔════╝██╔══██╗██╔════╝██╔════╝
//  █████╗  ███████║██║     █████╗
//  ██╔══╝  ██╔══██║██║     ██╔══╝
//  ██║     ██║  ██║╚██████╗███████╗
//  ╚═╝     ╚═╝  ╚═╝ ╚═════╝╚══════╝
//
//  A neural network taught 64 portraits inside Ethereum by the artist,
//  one image per transaction, then frozen forever. From its frozen
//  weights it creates 512 standalone contracts, each dreaming a face that
//  never existed, with built-in ownership and marketplace behavior.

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

//  ■ ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
//  Mind
//  ■ ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
//
//  How the mind works
//
//  A portrait is 32 by 32 cells, each a tone from 0 (the paper) to 9 (the
//  darkest ink). The mind keeps a memory of each of its 64 portraits: 31
//  numbers, and a 32nd input that never changes (64, the bias).
//
//  It draws a memory in two layers. The first layer, 127 rows of 32
//  weights, scores every hidden unit against the memory; of the 12
//  strongest units, those with a positive strength (the score divided by
//  64) speak, each with a voice (its strength, at most 127), and the bias
//  row always speaks with a voice of 64. The second layer, 128 rows of
//  1,024 weights (one for each cell), adds up each speaker's row times its
//  voice; a cell's sum divided by 1,024, rounded, is its tone.
//
//  A lesson shows the mind one portrait. In four passes it draws that
//  portrait's memory, compares the drawing with the portrait cell by cell,
//  and moves the memory toward it. On the last pass, from the portrait's
//  second lesson on, it corrects itself too: every cell whose sum strays
//  more than 384 (three eighths of a tone) from the portrait's tone (never
//  too dark where the portrait is the darkest ink, nor too light where it
//  is the paper) moves its weight one step in the second layer row of each
//  speaker with a voice of 8 or more (the bias row too), and each pulling
//  speaker's first layer row moves at most one step.
//
//  After the lessons the artist freezes the mind: for each of the 31
//  numbers, the median of the 64 memories and their spread (the width of
//  their middle half). Each Face dreams a memory near that median, by its
//  seed, and draws it with the frozen weights.
//
//  Numbers live in single bytes, offset by 128 (128 is zero, 1 is -127,
//  255 is +127); only the second layer is stored as plain signed bytes,
//  so that an untouched slot is a weight of 0, and gets its offset as it
//  is read. The arithmetic works on whole 256 bit words.

// Artificial After All: its parent knows its 256 pieces, each piece knows its owner
interface IArtificialAfterAll {
    function isArtificial(address artificial) external view returns (bool);
}

interface IArtificial {
    function owner() external view returns (address);
}

contract FaceToFace is IFaceToFace {
    // ━━━━━━━━━━━━━━━━━ Cells and tones
    uint256 public constant SIDE = 32;
    uint256 public constant CELLS = SIDE * SIDE;
    uint256 internal constant WORDS = CELLS / 32;                // a portrait's cells in 32 byte words
    uint256 internal constant IMAGE_BYTES = CELLS / 2;           // a portrait packed, two tones a byte
    uint256 public constant LEVELS = 10;                         // tones 0 (the paper) to 9 (the darkest ink)
    uint256 public constant TONE_SHIFT = 10;                     // one tone is 1,024 in a cell's sum

    // ━━━━━━━━━━━━━━━━━ The network
    uint256 internal constant SECOND_LAYER_ROWS = 128;      // second layer rows: the 127 units and the bias row
    uint256 internal constant HIDDEN = 127;                 // hidden units
    uint256 internal constant HIDDEN_SHIFT = 6;             // a unit's strength is its score divided by 64
    uint256 internal constant BIAS_VOICE = 64;              // the bias row always speaks, with this voice
    uint256 internal constant SPEAKERS = 12;                // the strongest units that speak
    uint256 internal constant BIRTH_SPREAD = 32;            // the first layer is born between -32 and +32
    uint256 internal constant BIRTH_SEED = 7;               // ...from this seed
    uint256 internal constant FIRST_LAYER_SLOT = 1 << 199;  // where the first layer is stored, a row per slot
    uint256 internal constant SECOND_LAYER_SLOT = 1 << 200; // the second layer, 32 slots a row, as plain signed bytes
    uint256 internal constant FIRST_LAYER_BYTES = 4064;     // 127 rows of 32 weights
    uint256 internal constant BIAS_INPUT = 0xc0;            // a memory's last byte: the fixed input 64, the bias
    uint256 internal constant CENTRE = 524288;              // 32 x 128 x 128: undoes the offset of 128 in both factors
    uint256 internal constant SPEAKER_BYTES = 96;           // a speaker: its second layer row, its voice, its unit

    // ━━━━━━━━━━━━━━━━━ Learning
    uint256 internal constant LAST_PASS = 3;                // four passes, 0 to 3
    int256 internal constant MEMORY_STEP = 32;              // a memory number moves at most 32 in a pass
    uint256 public constant MEMORY_SHIFT = 15;              // ...by its pull divided by 32,768
    uint256 public constant TOLERANCE = 384;                // a cell is off when its sum strays more than this
    uint256 internal constant MIN_VOICE = 8;                // a quieter speaker's row is not corrected
    uint256 public constant FIRST_LAYER_SHIFT = 18;         // a first layer weight moves by its pull divided by 262,144
    uint256 public constant FIRST_LAYER_STEP = 1;           // ...and at most one step a lesson
    uint256 public constant FIRST_LAYER_MAX = 127;          // first layer weights stay within -127 and +127
    uint256 public constant MAX_ROWS = 40;                  // more rows in one lesson: TooHeavy

    // ━━━━━━━━━━━━━━━━━ Portraits
    uint256 public constant PORTRAITS = 64;
    uint256 public constant MIN_LESSONS = 15;               // the artist may freeze the mind once every portrait had 15

    // ━━━━━━━━━━━━━━━━━ Dreaming
    uint256 public constant DREAM_REACH = 32;               // how far a dream strays from the median, with the spread

    // ━━━━━━━━━━━━━━━━━ Supply
    uint256 public constant thisMany = 512;                 // the Faces, in all
    uint256 public constant thisMuch = 0.128 ether;         // a Face's price, after the artist's
    uint256 public constant thisForArtist = 64;             // the artist's Faces, free

    // ━━━━━━━━━━━━━━━━━ Collectors
    IArtificialAfterAll public constant artificialAfterAll =
        IArtificialAfterAll(0xa7a3022249415e25752C4cF8696c2418DEfdF2Db);

    // ━━━━━━━━━━━━━━━━━ Words
    // Eight 32 bit lanes in one word, so one multiplication adds eight products; masks for bytes and their high bits;
    // the memory of a portrait never taught (31 zeros and the bias)
    uint256 internal constant LANE_LOW_BYTE = 0x000000ff000000ff000000ff000000ff000000ff000000ff000000ff000000ff;
    uint256 internal constant SWAP_32 = 0x00000000ffffffff00000000ffffffff00000000ffffffff00000000ffffffff;
    uint256 internal constant SWAP_64 = 0x0000000000000000ffffffffffffffff0000000000000000ffffffffffffffff;
    uint256 internal constant LANE_ONES = 0x0000000100000001000000010000000100000001000000010000000100000001;
    uint256 internal constant LANE_SIGN = 0x8000000080000000800000008000000080000000800000008000000080000000;
    uint256 internal constant BYTE_HIGH_BITS = 0x8080808080808080808080808080808080808080808080808080808080808080;
    uint256 internal constant BYTE_ONES = 0x0101010101010101010101010101010101010101010101010101010101010101;
    uint256 internal constant BLANK_MEMORY = 0x80808080808080808080808080808080808080808080808080808080808080c0;

    // ━━━━━━━━━━━━━━━━━ Memory map
    // Where a lesson keeps its work in EVM memory (offsets from mem). raise: the cells drawn too light (their weights
    // go up); lower: the cells drawn too dark
    uint256 internal constant MEM_FIRST_LAYER = 0;           // the first layer, 127 rows of 32 bytes
    uint256 internal constant MEM_FIRST_ROW_SUMS = 4096;           // each first layer row's sum, to undo the offset
    uint256 internal constant MEM_STRENGTHS = 8192;          // every unit's strength
    uint256 internal constant MEM_CACHED_ROWS = 12288;        // where each second layer row is cached (0: not read yet)
    uint256 internal constant MEM_CHANGED_WORDS = 16384;           // each second layer row's changed words, a bit each
    uint256 internal constant MEM_TOP_UNITS = 20480;         // the 12 strongest units, in order
    uint256 internal constant MEM_TOP_STRENGTHS = 20864;     // ...and their strengths
    uint256 internal constant MEM_SPEAKERS = 21248;          // the speakers, SPEAKER_BYTES each
    uint256 internal constant MEM_PULLS = 22496;         // each speaker's pull
    uint256 internal constant MEM_NEXT_ROW = 22880;          // where the next row read is cached
    uint256 internal constant MEM_LOWER_COUNT = 22912;       // how many cells are too dark
    uint256 internal constant MEM_RAISE_COUNT = 22944;       // how many cells are too light
    uint256 internal constant MEM_VOICES = 22976;            // the speakers' voices, added
    uint256 internal constant MEM_OFF_COUNT = 23008;         // how many words hold a cell off
    uint256 internal constant MEM_PORTRAIT = 23040;             // the portrait, a tone a byte
    uint256 internal constant MEM_RAISE_CELLS = 24064;       // the cells too light, 0xff each
    uint256 internal constant MEM_LOWER_CELLS = 25088;       // the cells too dark, 0xff each
    uint256 internal constant MEM_OFF_WORDS = 26112;         // the numbers of the words that hold a cell off
    uint256 internal constant MEM_SUMS = 27136;              // every cell's sum, a 32 bit lane each
    uint256 internal constant MEM_TONES = 31232;             // the tones drawn (first, the portrait packed)
    uint256 internal constant MEM_ROW_CACHE = 32256;         // the second layer rows read
    // a cached row: 64 bytes in front (where the digest and the row's number go when it is chained), then its weights
    uint256 internal constant CACHED_ROW_BYTES = 64 + CELLS;

    // ━━━━━━━━━━━━━━━━━ Immutables
    address public immutable artist;

    // ━━━━━━━━━━━━━━━━━ State
    uint256 public lessons;                 // lessons given
    bytes32 public history;                 // every lesson chained in one hash
    bool public frozen;
    uint256[64] public memoryOf;            // each portrait's memory (0 until its first lesson)
    uint256[64] public lessonsOf;           // each portrait's lessons
    uint256 public frozenMedian;            // at the freeze: the median memory
    uint256 public frozenSpread;            // ...and the spread of the 64 memories
    uint256 public created;                 // Faces created
    mapping(address => bool) public isFace; // every Face this mind created
    uint256 public publicMintAt;            // the end of the collectors phase (set by the 64th Face)

    // ━━━━━━━━━━━━━━━━━ Events
    // number counts from 0; image is the portrait as taught, packed; learned: the weights were corrected; history: the
    // chain after this lesson, keccak256(history, number, portrait, image, memory, digest of the weights changed)
    event Lesson(
        uint256 indexed number,
        uint256 indexed portrait,
        uint256 lessonsOfPortrait,
        uint256 lossBefore,
        bool learned,
        bytes32 history,
        bytes image
    );
    event Frozen(uint256 lessons);
    event Created(address indexed artpiece, address indexed minter, uint256 seed);

    // ━━━━━━━━━━━━━━━━━ Errors
    error NotArtist();
    error SoldOut();
    error WrongAmount();
    error TransferFailed();
    error NotFrozen();
    error AlreadyFrozen();
    error NoSuchPortrait();
    error WrongLength();      // the image is not 512 bytes
    error BadTone();          // a tone above 9
    error TooHeavy();         // more than MAX_ROWS second layer rows
    error TooFewLessons();    // a portrait has fewer than MIN_LESSONS
    error NotArtificialOwner();// not a piece of Artificial After All, or not the caller's

    // ━━━━━━━━━━━━━━━━━ Modifiers
    modifier onlyArtist() {
        if (msg.sender != artist) revert NotArtist();
        _;
    }

    // ━━━━━━━━━━━━━━━━━ Constructor
    // The mind is born: the artist, and a first layer of small random weights (SplitMix64 from BIRTH_SEED, each
    // between -32 and +32). The second layer starts at zero: an untouched slot reads as a weight of 0.
    constructor() {
        artist = msg.sender;
        assembly ("memory-safe") {
            function splitMix64(x) -> z {
                x := and(add(x, 0x9E3779B97F4A7C15), 0xffffffffffffffff)
                z := and(mul(xor(x, shr(30, x)), 0xBF58476D1CE4E5B9), 0xffffffffffffffff)
                z := and(mul(xor(z, shr(27, z)), 0x94D049BB133111EB), 0xffffffffffffffff)
                z := xor(z, shr(31, z))
            }
            let base := shl(40, BIRTH_SEED)
            let draft := mload(0x40)
            for { let k := 0 } lt(k, FIRST_LAYER_BYTES) { k := add(k, 1) } {
                mstore8(add(draft, k), add(sub(mod(splitMix64(or(base, k)), add(shl(1, BIRTH_SPREAD), 1)), BIRTH_SPREAD), 128))
            }
            for { let j := 0 } lt(j, HIDDEN) { j := add(j, 1) } { sstore(add(FIRST_LAYER_SLOT, j), mload(add(draft, shl(5, j)))) }
        }
    }

    //  ■ ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    //  Lessons
    //  ■ ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    // ━━━━━━━━━━━━━━━━━ Thinking
    // Wake: the first layer from storage into memory, each row's sum (to undo the offset of 128), an empty row cache
    function _wake() internal view returns (uint256 mem) {
        // room for MAX_ROWS rows and one more pass's 12 (the bias row is always read in the first pass), before
        // TooHeavy
        uint256 end = MEM_ROW_CACHE + (MAX_ROWS + SPEAKERS) * CACHED_ROW_BYTES;
        assembly ("memory-safe") {
            mem := mload(0x40)
            mstore(0x40, add(mem, end))
            for { let j := 0 } lt(j, HIDDEN) { j := add(j, 1) } { mstore(add(mem, shl(5, j)), sload(add(FIRST_LAYER_SLOT, j))) }
            for { let j := 0 } lt(j, HIDDEN) { j := add(j, 1) } {
                let w := mload(add(mem, shl(5, j)))
                let s := add(shr(224, mul(and(w, LANE_LOW_BYTE), LANE_ONES)), shr(224, mul(and(shr(8, w), LANE_LOW_BYTE), LANE_ONES)))
                s := add(s, add(shr(224, mul(and(shr(16, w), LANE_LOW_BYTE), LANE_ONES)), shr(224, mul(and(shr(24, w), LANE_LOW_BYTE), LANE_ONES))))
                mstore(add(add(mem, MEM_FIRST_ROW_SUMS), shl(5, j)), s)
            }
            for { let j := 0 } lt(j, SECOND_LAYER_ROWS) { j := add(j, 1) } {
                mstore(add(add(mem, MEM_CACHED_ROWS), shl(5, j)), 0)
                mstore(add(add(mem, MEM_CHANGED_WORDS), shl(5, j)), 0)
            }
            mstore(add(mem, MEM_NEXT_ROW), add(mem, MEM_ROW_CACHE))
        }
    }

    // Who speaks for this memory: every unit's strength (its row times the memory, the offsets undone, divided by 64),
    // the 12 strongest with a positive strength, each with its voice (at most 127), and the bias row; each speaker's
    // second layer row read from storage once and kept
    function _speakers(uint256 mem, uint256 memoryWord) internal view returns (uint256 speaking) {
        uint256 words = WORDS;
        uint256 rowBytes = CACHED_ROW_BYTES;
        assembly ("memory-safe") {
            // the lanes of a word in the opposite order: a lane by lane product then sums to a dot product
            function reverseLanes(x) -> r {
                x := or(shl(128, x), shr(128, x))
                x := or(shl(64, and(x, SWAP_64)), and(shr(64, x), SWAP_64))
                r := or(shl(32, and(x, SWAP_32)), and(shr(32, x), SWAP_32))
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
                mstore(add(add(mem, MEM_STRENGTHS), shl(5, j)), strength)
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
            let list := add(mem, MEM_SPEAKERS)
            let voices := 0
            for { let e := 0 } lt(e, found) { e := add(e, 1) } {
                let strength := mload(add(topStrengths, shl(5, e)))
                if sgt(strength, 0) {
                    let voice := strength
                    if sgt(voice, 127) { voice := 127 }
                    let speaker := add(list, mul(speaking, SPEAKER_BYTES))
                    mstore(add(speaker, 32), voice)
                    mstore(add(speaker, 64), mload(add(topUnits, shl(5, e))))
                    speaking := add(speaking, 1)
                    voices := add(voices, voice)
                }
            }
            {
                let speaker := add(list, mul(speaking, SPEAKER_BYTES))
                mstore(add(speaker, 32), BIAS_VOICE)
                mstore(add(speaker, 64), HIDDEN)
                speaking := add(speaking, 1)
                voices := add(voices, BIAS_VOICE)
            }
            for { let e := 0 } lt(e, speaking) { e := add(e, 1) } {
                let speaker := add(list, mul(e, SPEAKER_BYTES))
                let j := mload(add(speaker, 64))
                let place := add(add(mem, MEM_CACHED_ROWS), shl(5, j))
                let row := mload(place)
                if iszero(row) {
                    let nextRow := add(mem, MEM_NEXT_ROW)
                    row := add(mload(nextRow), 64)
                    mstore(nextRow, add(mload(nextRow), rowBytes))
                    let slot := add(SECOND_LAYER_SLOT, mul(j, words))
                    for { let b := 0 } lt(b, words) { b := add(b, 1) } {
                        mstore(add(row, shl(5, b)), xor(sload(add(slot, b)), BYTE_HIGH_BITS))
                    }
                    mstore(place, row)
                }
                mstore(speaker, row)
            }
            mstore(add(mem, MEM_VOICES), voices)
        }
    }

    // Every cell's sum: each speaker's weight for it times the speaker's voice (still offset by 128 times the voices)
    function _sumCells(uint256 mem, uint256 speaking) internal pure {
        uint256 words = WORDS;
        assembly ("memory-safe") {
            let list := add(mem, MEM_SPEAKERS)
            let listEnd := add(list, mul(speaking, SPEAKER_BYTES))
            let sums := add(mem, MEM_SUMS)
            for { let b := 0 } lt(b, words) { b := add(b, 1) } {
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
        }
    }

    // The drawing against the portrait: a cell is too dark when its sum is more than TOLERANCE above 1,024 times the
    // portrait's tone (unless
    // the portrait is the darkest ink there), too light when more than TOLERANCE below (unless it is the paper). Marks
    // those cells, counts them, and lists the words that hold any.
    function _compare(uint256 mem) internal pure returns (uint256 cellsOff) {
        uint256 words = WORDS;
        uint256 toneShift = TONE_SHIFT;
        uint256 tolerance = TOLERANCE;
        uint256 levels = LEVELS;
        assembly ("memory-safe") {
            function countLanes(v) -> c { c := shr(224, mul(shr(31, v), LANE_ONES)) }
            let voices := mload(add(mem, MEM_VOICES))
            let lift := mul(shl(7, voices), LANE_ONES)
            let above := mul(add(add(tolerance, 1), shl(7, voices)), LANE_ONES)
            let tolerances := mul(tolerance, LANE_ONES)
            let darkest := mul(sub(0x80000000, sub(levels, 1)), LANE_ONES)
            let paper := mul(0x7fffffff, LANE_ONES)
            let lower := 0
            let raise := 0
            let offWords := 0
            for { let b := 0 } lt(b, words) { b := add(b, 1) } {
                let portraitWord := mload(add(add(mem, MEM_PORTRAIT), shl(5, b)))
                let raiseCells := 0
                let lowerCells := 0
                for { let q := 0 } lt(q, 4) { q := add(q, 1) } {
                    let a := mload(add(add(mem, MEM_SUMS), add(shl(7, b), shl(5, q))))
                    let targets := and(shr(shl(3, q), portraitWord), LANE_LOW_BYTE)
                    let t := shl(toneShift, targets)
                    let notDarkest := not(and(add(targets, darkest), LANE_SIGN))
                    let notPaper := and(add(targets, paper), LANE_SIGN)
                    let tooDark := and(and(sub(add(a, LANE_SIGN), add(t, above)), LANE_SIGN), notDarkest)
                    let tooLight := and(and(not(sub(add(a, add(LANE_SIGN, tolerances)), add(t, lift))), LANE_SIGN), notPaper)
                    lower := add(lower, countLanes(tooDark))
                    raise := add(raise, countLanes(tooLight))
                    lowerCells := or(lowerCells, shl(shl(3, q), mul(shr(31, tooDark), 0xff)))
                    raiseCells := or(raiseCells, shl(shl(3, q), mul(shr(31, tooLight), 0xff)))
                }
                mstore(add(add(mem, MEM_RAISE_CELLS), shl(5, b)), raiseCells)
                mstore(add(add(mem, MEM_LOWER_CELLS), shl(5, b)), lowerCells)
                if or(raiseCells, lowerCells) {
                    mstore(add(add(mem, MEM_OFF_WORDS), shl(5, offWords)), b)
                    offWords := add(offWords, 1)
                }
            }
            mstore(add(mem, MEM_LOWER_COUNT), lower)
            mstore(add(mem, MEM_RAISE_COUNT), raise)
            mstore(add(mem, MEM_OFF_COUNT), offWords)
            cellsOff := add(lower, raise)
        }
    }

    // The memory's step toward the portrait: each speaker's pull (its weights over the cells off, too dark against too
    // light), then each memory number moves against the pulls times the speakers' first layer weights for it, divided
    // by 32,768 (rounded half up), at most MEMORY_STEP, within -127 and +127. A speaker at full voice (strength 127 or
    // more) does not pull, nor does the bias row
    function _memoryStep(uint256 mem, uint256 memoryWord, uint256 speaking) internal pure returns (uint256 next) {
        uint256 shift = MEMORY_SHIFT;
        assembly ("memory-safe") {
            function byteSum(x) -> s {
                s := shr(240, mul(add(and(x, 0x00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff),
                    and(shr(8, x), 0x00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff)),
                    0x0001000100010001000100010001000100010001000100010001000100010001))
            }
            let list := add(mem, MEM_SPEAKERS)
            let pulls := add(mem, MEM_PULLS)
            let offWords := mload(add(mem, MEM_OFF_COUNT))
            // the weights' offset of 128, undone: 128 for each cell too dark, less 128 for each too light
            let offsetUndone := mul(128, sub(mload(add(mem, MEM_LOWER_COUNT)), mload(add(mem, MEM_RAISE_COUNT))))
            for { let e := 0 } lt(e, sub(speaking, 1)) { e := add(e, 1) } {
                let speaker := add(list, mul(e, SPEAKER_BYTES))
                let j := mload(add(speaker, 64))
                let strength := mload(add(add(mem, MEM_STRENGTHS), shl(5, j)))
                let pull := 0
                if slt(strength, 127) {
                    let row := mload(speaker)
                    for { let k := 0 } lt(k, offWords) { k := add(k, 1) } {
                        let b := mload(add(add(mem, MEM_OFF_WORDS), shl(5, k)))
                        let w := mload(add(row, shl(5, b)))
                        pull := add(pull, sub(byteSum(and(w, mload(add(add(mem, MEM_LOWER_CELLS), shl(5, b))))),
                                        byteSum(and(w, mload(add(add(mem, MEM_RAISE_CELLS), shl(5, b)))))))
                    }
                    pull := sub(pull, offsetUndone)
                }
                mstore(add(pulls, shl(5, e)), pull)
            }
            next := and(memoryWord, 0xff)
            let half := shl(sub(shift, 1), 1)
            for { let i := 0 } lt(i, 31) { i := add(i, 1) } {
                let numberPull := 0
                for { let e := 0 } lt(e, sub(speaking, 1)) { e := add(e, 1) } {
                    let pull := mload(add(pulls, shl(5, e)))
                    if pull {
                        let j := mload(add(add(list, mul(e, SPEAKER_BYTES)), 64))
                        numberPull := add(numberPull, mul(pull, sub(byte(i, mload(add(mem, shl(5, j)))), 128)))
                    }
                }
                let step := sar(shift, add(numberPull, half))
                if sgt(step, MEMORY_STEP) { step := MEMORY_STEP }
                if slt(step, sub(0, MEMORY_STEP)) { step := sub(0, MEMORY_STEP) }
                let z := sub(sub(byte(i, memoryWord), 128), step)
                if sgt(z, 127) { z := 127 }
                if slt(z, sub(0, 127)) { z := sub(0, 127) }
                next := or(next, shl(sub(248, shl(3, i)), add(z, 128)))
            }
        }
    }

    // The second layer learns: in the row of every speaker with a voice of at least MIN_VOICE (the bias row too), the
    // weight of each cell off moves one step, up where the cell was too light, down where too dark, within -127 and
    // +127
    function _correctSecondLayer(uint256 mem, uint256 speaking) internal pure {
        assembly ("memory-safe") {
            function hasZeroByte(v) -> r {
                r := and(and(sub(v, BYTE_ONES), not(v)), BYTE_HIGH_BITS)
            }
            let list := add(mem, MEM_SPEAKERS)
            let offWords := mload(add(mem, MEM_OFF_COUNT))
            let changedWords := 0
            for { let k := 0 } lt(k, offWords) { k := add(k, 1) } { changedWords := or(changedWords, shl(mload(add(add(mem, MEM_OFF_WORDS), shl(5, k))), 1)) }
            for { let e := 0 } lt(e, speaking) { e := add(e, 1) } {
                let speaker := add(list, mul(e, SPEAKER_BYTES))
                if iszero(lt(mload(add(speaker, 32)), MIN_VOICE)) {
                    let row := mload(speaker)
                    for { let k := 0 } lt(k, offWords) { k := add(k, 1) } {
                        let b := mload(add(add(mem, MEM_OFF_WORDS), shl(5, k)))
                        let place := add(row, shl(5, b))
                        let w := mload(place)
                        let raiseCells := mload(add(add(mem, MEM_RAISE_CELLS), shl(5, b)))
                        let lowerCells := mload(add(add(mem, MEM_LOWER_CELLS), shl(5, b)))
                        let raiseOnes := and(raiseCells, BYTE_ONES)
                        let lowerOnes := and(lowerCells, BYTE_ONES)
                        // a weight at its edge (+127 to raise, -127 to lower) is left: then cell by cell, else the
                        // word at once
                        let atEdge := or(hasZeroByte(or(xor(and(w, raiseCells), raiseCells), not(raiseCells))), hasZeroByte(or(xor(and(w, lowerCells), lowerOnes), not(lowerCells))))
                        switch atEdge
                        case 0 { w := sub(add(w, raiseOnes), lowerOnes) }
                        default {
                            for { let n := 0 } lt(n, 32) { n := add(n, 1) } {
                                let one := shl(sub(248, shl(3, n)), 1)
                                if and(byte(n, raiseCells), lt(byte(n, w), 255)) { w := add(w, one) }
                                if and(byte(n, lowerCells), gt(byte(n, w), 1)) { w := sub(w, one) }
                            }
                        }
                        mstore(place, w)
                    }
                    let changed := add(add(mem, MEM_CHANGED_WORDS), shl(5, mload(add(speaker, 64))))
                    mstore(changed, or(mload(changed), changedWords))
                }
            }
        }
    }

    // The first layer learns: each pulling speaker's weights move by its pull times this pass's memory, divided by
    // 262,144 (rounded half up), at most one step, within -127 and +127; the bias weight never moves; a changed row
    // gets its new sum
    function _correctFirstLayer(uint256 mem, uint256 memoryWord, uint256 speaking) internal pure returns (uint256 changedFirstRows) {
        assembly ("memory-safe") {
            let list := add(mem, MEM_SPEAKERS)
            let pulls := add(mem, MEM_PULLS)
            let half := shl(sub(FIRST_LAYER_SHIFT, 1), 1)
            for { let e := 0 } lt(e, sub(speaking, 1)) { e := add(e, 1) } {
                let pull := mload(add(pulls, shl(5, e)))
                if pull {
                    let j := mload(add(add(list, mul(e, SPEAKER_BYTES)), 64))
                    let place := add(mem, shl(5, j))
                    let w := mload(place)
                    let next := w
                    for { let i := 0 } lt(i, 31) { i := add(i, 1) } {
                        let step := sar(FIRST_LAYER_SHIFT, add(mul(pull, sub(byte(i, memoryWord), 128)), half))
                        if sgt(step, FIRST_LAYER_STEP) { step := FIRST_LAYER_STEP }
                        if slt(step, sub(0, FIRST_LAYER_STEP)) { step := sub(0, FIRST_LAYER_STEP) }
                        if step {
                            let v := sub(sub(byte(i, w), 128), step)
                            if sgt(v, FIRST_LAYER_MAX) { v := FIRST_LAYER_MAX }
                            if slt(v, sub(0, FIRST_LAYER_MAX)) { v := sub(0, FIRST_LAYER_MAX) }
                            let at := sub(248, shl(3, i))
                            next := or(and(next, not(shl(at, 0xff))), shl(at, add(v, 128)))
                        }
                    }
                    if iszero(eq(next, w)) {
                        mstore(place, next)
                        let s := add(shr(224, mul(and(next, LANE_LOW_BYTE), LANE_ONES)), shr(224, mul(and(shr(8, next), LANE_LOW_BYTE), LANE_ONES)))
                        s := add(s, add(shr(224, mul(and(shr(16, next), LANE_LOW_BYTE), LANE_ONES)), shr(224, mul(and(shr(24, next), LANE_LOW_BYTE), LANE_ONES))))
                        mstore(add(add(mem, MEM_FIRST_ROW_SUMS), shl(5, j)), s)
                        changedFirstRows := or(changedFirstRows, shl(j, 1))
                    }
                }
            }
        }
    }

    // The rows that changed, back to storage; the digest chains the whole first layer onto the second layer's
    function _saveFirstLayer(uint256 mem, uint256 changedFirstRows, bytes32 before) internal returns (bytes32 digest) {
        assembly ("memory-safe") {
            for { let j := 0 } lt(j, HIDDEN) { j := add(j, 1) } {
                if and(shr(j, changedFirstRows), 1) { sstore(add(FIRST_LAYER_SLOT, j), mload(add(mem, shl(5, j)))) }
            }
            let h := keccak256(add(mem, MEM_FIRST_LAYER), FIRST_LAYER_BYTES)
            let f := mload(0x40)
            mstore(f, before)
            mstore(add(f, 32), h)
            digest := keccak256(f, 64)
        }
    }

    // How many second layer rows this lesson has read (it may read at most MAX_ROWS)
    function _rowsRead(uint256 mem) internal pure returns (uint256 r) {
        uint256 rowBytes = CACHED_ROW_BYTES;
        assembly ("memory-safe") {
            r := div(sub(mload(add(mem, MEM_NEXT_ROW)), add(mem, MEM_ROW_CACHE)), rowBytes)
        }
    }

    // The words that changed, back to storage; the digest chains every changed row, with its number
    function _saveSecondLayer(uint256 mem) internal returns (bytes32 digest) {
        uint256 words = WORDS;
        uint256 cells = CELLS;
        assembly ("memory-safe") {
            for { let j := 0 } lt(j, SECOND_LAYER_ROWS) { j := add(j, 1) } {
                let changed := mload(add(add(mem, MEM_CHANGED_WORDS), shl(5, j)))
                if changed {
                    let row := mload(add(add(mem, MEM_CACHED_ROWS), shl(5, j)))
                    let slot := add(SECOND_LAYER_SLOT, mul(j, words))
                    for { let b := 0 } lt(b, words) { b := add(b, 1) } {
                        if and(shr(b, changed), 1) { sstore(add(slot, b), xor(mload(add(row, shl(5, b))), BYTE_HIGH_BITS)) }
                    }
                    mstore(sub(row, 64), digest)
                    mstore(sub(row, 32), j)
                    digest := keccak256(sub(row, 64), add(64, cells))
                }
            }
        }
    }

    // How far the drawing is from the portrait: the tones' absolute differences, cell by cell, added
    function _loss(uint256 mem) internal pure returns (uint256 s) {
        uint256 cells = CELLS;
        assembly ("memory-safe") {
            function byteSum(x) -> r {
                r := shr(240, mul(add(and(x, 0x00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff),
                    and(shr(8, x), 0x00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff)),
                    0x0001000100010001000100010001000100010001000100010001000100010001))
            }
            function distance(a, b) -> r {
                let d1 := sub(or(a, BYTE_HIGH_BITS), b)
                let gm := mul(shr(7, and(d1, BYTE_HIGH_BITS)), 0xff)
                let d2 := sub(or(b, BYTE_HIGH_BITS), a)
                r := or(and(and(d1, 0x7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f), gm),
                        and(and(d2, 0x7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f), not(gm)))
            }
            for { let o := 0 } lt(o, cells) { o := add(o, 32) } {
                s := add(s, byteSum(distance(mload(add(add(mem, MEM_TONES), o)), mload(add(add(mem, MEM_PORTRAIT), o)))))
            }
        }
    }

    // Every cell's tone: its sum (the offset undone) divided by 1,024, rounded half up, 0 to 9
    function _tones(uint256 mem) internal pure {
        uint256 words = WORDS;
        uint256 toneShift = TONE_SHIFT;
        uint256 levels = LEVELS;
        assembly ("memory-safe") {
            let lift := shl(7, mload(add(mem, MEM_VOICES)))
            let half := shl(sub(toneShift, 1), 1)
            for { let b := 0 } lt(b, words) { b := add(b, 1) } {
                let toneWord := 0
                for { let q := 0 } lt(q, 4) { q := add(q, 1) } {
                    let a := add(mload(add(add(mem, MEM_SUMS), add(shl(7, b), shl(5, q)))), LANE_SIGN)
                    let c := 0
                    for { let k := 1 } lt(k, levels) { k := add(k, 1) } {
                        c := add(c, shr(31, and(sub(a, mul(add(sub(shl(toneShift, k), half), lift), LANE_ONES)), LANE_SIGN)))
                    }
                    toneWord := or(toneWord, shl(shl(3, q), c))
                }
                mstore(add(add(mem, MEM_TONES), shl(5, b)), toneWord)
            }
        }
    }

    // A memory drawn: its speakers, the cells' sums, the tones
    function _draw(uint256 mem, uint256 memoryWord) internal view {
        uint256 speaking = _speakers(mem, memoryWord);
        _sumCells(mem, speaking);
        _tones(mem);
    }

    // A portrait arrives packed, two tones a byte (the high half first); here one tone a byte
    function _unpackPortrait(uint256 dst, uint256 src, uint256 packedBytes) internal pure {
        assembly ("memory-safe") {
            for { let i := 0 } lt(i, packedBytes) { i := add(i, 16) } {
                let x := shr(128, mload(add(src, i)))
                x := and(or(x, shl(64, x)), 0x0000000000000000ffffffffffffffff0000000000000000ffffffffffffffff)
                x := and(or(x, shl(32, x)), 0x00000000ffffffff00000000ffffffff00000000ffffffff00000000ffffffff)
                x := and(or(x, shl(16, x)), 0x0000ffff0000ffff0000ffff0000ffff0000ffff0000ffff0000ffff0000ffff)
                x := and(or(x, shl(8, x)), 0x00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff00ff)
                let hi := and(shr(4, x), 0x000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f)
                let lo := and(x, 0x000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f000f)
                mstore(add(dst, shl(1, i)), or(shl(8, hi), lo))
            }
        }
    }

    // Any tone above 9 (a lesson with one is refused)
    function _badTones(uint256 portraitTones) internal pure returns (uint256 bad) {
        uint256 cells = CELLS;
        uint256 limit = (128 - LEVELS) * BYTE_ONES;
        assembly ("memory-safe") {
            for { let o := 0 } lt(o, cells) { o := add(o, 32) } { bad := or(bad, and(add(mload(add(portraitTones, o)), limit), BYTE_HIGH_BITS)) }
        }
    }

    // ━━━━━━━━━━━━━━━━━ Teach
    /// @notice one lesson: the artist shows the mind a portrait (0 to 63), its 1,024 tones packed two a byte
    function teach(uint256 portrait, bytes calldata image) external onlyArtist {
        if (frozen) revert AlreadyFrozen();
        if (portrait >= PORTRAITS) revert NoSuchPortrait();
        if (image.length != IMAGE_BYTES) revert WrongLength();
        _learn(portrait, image, lessonsOf[portrait]);
        lessons += 1;
    }

    // ━━━━━━━━━━━━━━━━━ Lesson
    // Four passes over the portrait's memory: draw, compare, step. The first pass measures the loss; the last corrects
    // the weights (not on a portrait's first lesson, nor when nothing is off). Then the memory is kept, and the lesson
    // chained into the history and told in the Lesson event, with the portrait itself.
    function _learn(uint256 portrait, bytes calldata image, uint256 lessonsSoFar) internal {
        uint256 mem = _wake();
        // the packed portrait lands where the tones will go, then is unpacked a tone a byte
        assembly ("memory-safe") { calldatacopy(add(mem, MEM_TONES), image.offset, image.length) }
        _unpackPortrait(mem + MEM_PORTRAIT, mem + MEM_TONES, IMAGE_BYTES);
        if (_badTones(mem + MEM_PORTRAIT) != 0) revert BadTone();
        bool firstLesson = lessonsSoFar == 0;
        bool learned;
        uint256 memoryWord = firstLesson ? BLANK_MEMORY : memoryOf[portrait];
        uint256 cellsOff;
        uint256 lossBefore;
        uint256 changedFirstRows;
        for (uint256 pass = 0; pass <= LAST_PASS; pass++) {
            uint256 speaking = _speakers(mem, memoryWord);
            if (_rowsRead(mem) > MAX_ROWS) revert TooHeavy();
            _sumCells(mem, speaking);
            cellsOff = _compare(mem);
            if (pass == 0) {
                _tones(mem);
                lossBefore = _loss(mem);
            }
            uint256 next = _memoryStep(mem, memoryWord, speaking);
            if (pass == LAST_PASS && !firstLesson && cellsOff > 0) {
                _correctSecondLayer(mem, speaking);
                changedFirstRows = _correctFirstLayer(mem, memoryWord, speaking);
                learned = true;
            }
            memoryWord = next;
        }
        bytes32 digest = _saveSecondLayer(mem);
        if (learned) digest = _saveFirstLayer(mem, changedFirstRows, digest);
        memoryOf[portrait] = memoryWord;
        lessonsOf[portrait] = lessonsSoFar + 1;
        uint256 number = lessons;
        bytes32 h = keccak256(abi.encodePacked(history, number, portrait, image, memoryWord, digest));
        history = h;
        emit Lesson(number, portrait, lessonsSoFar + 1, lossBefore, learned, h, image);
    }

    // ━━━━━━━━━━━━━━━━━ Drawings
    function _copyTones(uint256 mem) internal pure returns (bytes memory out) {
        uint256 cells = CELLS;
        out = new bytes(cells);
        assembly ("memory-safe") {
            for { let o := 0 } lt(o, cells) { o := add(o, 32) } { mstore(add(add(out, 32), o), mload(add(add(mem, MEM_TONES), o))) }
        }
    }

    /// @notice any memory, drawn by the mind as it is now: 1,024 tones (the memory's last byte is replaced by the
    ///         bias input)
    function drawMemory(uint256 memoryWord) public view returns (bytes memory) {
        uint256 mem = _wake();
        _draw(mem, (memoryWord & ~uint256(0xff)) | BIAS_INPUT);
        return _copyTones(mem);
    }

    /// @notice a portrait as the mind remembers it now (one not yet taught: the blank memory)
    function recall(uint256 portrait) external view returns (bytes memory) {
        if (portrait >= PORTRAITS) revert NoSuchPortrait();
        uint256 memoryWord = memoryOf[portrait];
        return drawMemory(memoryWord == 0 ? BLANK_MEMORY : memoryWord);
    }

    /// @notice after the freeze: the median memory, drawn
    function collective() external view returns (bytes memory) {
        if (!frozen) revert NotFrozen();
        return drawMemory(frozenMedian);
    }

    //  ■ ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    //  Freeze
    //  ■ ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    /// @notice the end of the lessons, forever: for each of the 31 memory numbers, the median of the 64 portraits'
    ///         memories and their spread (the 48th of 64 minus the 16th), found by counting, not sorting
    function freeze() external onlyArtist {
        if (frozen) revert AlreadyFrozen();
        for (uint256 k = 0; k < PORTRAITS; k++) {
            if (lessonsOf[k] < MIN_LESSONS) revert TooFewLessons();
        }
        // for each number, how many memories hold each value: 31 x 32 words, eight 32 bit counters a word
        uint256[] memory histogram = new uint256[](992);
        assembly ("memory-safe") {
            let counts := add(histogram, 32)
            for { let k := 0 } lt(k, PORTRAITS) { k := add(k, 1) } {
                let x := sload(add(memoryOf.slot, k))
                for { let i := 0 } lt(i, 31) { i := add(i, 1) } {
                    let u := byte(i, x)
                    let q := add(counts, shl(5, add(shl(5, i), shr(3, u))))
                    mstore(q, add(mload(q), shl(shl(5, and(u, 7)), 1)))
                }
            }
        }
        uint256 n = PORTRAITS;
        uint256[3] memory ranks = [(n - 1) / 4 + 1, (n - 1) / 2 + 1, (3 * (n - 1)) / 4 + 1];
        uint256 median = BIAS_INPUT;
        uint256 spread;
        for (uint256 i = 0; i < 31; i++) {
            uint256[3] memory quartiles;
            uint256 found;
            uint256 seen;
            for (uint256 wordAt = 0; wordAt < 32 && found < 3; wordAt++) {
                uint256 w = histogram[i * 32 + wordAt];
                if (w == 0) continue;
                for (uint256 lane = 0; lane < 8 && found < 3; lane++) {
                    seen += (w >> (32 * lane)) & 0xffffffff;
                    while (found < 3 && seen >= ranks[found]) {
                        quartiles[found] = wordAt * 8 + lane;
                        found++;
                    }
                }
            }
            median |= quartiles[1] << (248 - 8 * i);
            spread |= (quartiles[2] - quartiles[0]) << (248 - 8 * i);
        }
        frozenMedian = median;
        frozenSpread = spread;
        frozen = true;
        emit Frozen(lessons);
    }

    //  ■ ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    //  Dreams
    //  ■ ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    // ━━━━━━━━━━━━━━━━━ What a Face reads
    /// @notice where the Faces dream: the frozen median and spread
    function dreamSpace() external view returns (uint256 median, uint256 spread) {
        if (!frozen) revert NotFrozen();
        return (frozenMedian, frozenSpread);
    }

    /// @notice the second layer rows a Face needs (the mask names them, in the order of their numbers; bits above
    ///         127 are ignored), each 1,024 weights, offset by 128
    function secondLayer(uint256 mask) external view returns (bytes memory out) {
        uint256 words = WORDS;
        mask &= (uint256(1) << SECOND_LAYER_ROWS) - 1;
        uint256 n;
        for (uint256 x = mask; x != 0; x &= x - 1) n++;
        out = new bytes(n * words * 32);
        assembly ("memory-safe") {
            let o := add(out, 32)
            for { let j := 0 } lt(j, SECOND_LAYER_ROWS) { j := add(j, 1) } {
                if and(shr(j, mask), 1) {
                    let slot := add(SECOND_LAYER_SLOT, mul(j, words))
                    for { let b := 0 } lt(b, words) { b := add(b, 1) } {
                        mstore(o, xor(sload(add(slot, b)), BYTE_HIGH_BITS))
                        o := add(o, 32)
                    }
                }
            }
        }
    }

    /// @notice the whole first layer: 127 rows of 32 weights, offset by 128
    function firstLayer() external view returns (bytes memory out) {
        out = new bytes(FIRST_LAYER_BYTES);
        assembly ("memory-safe") {
            for { let j := 0 } lt(j, HIDDEN) { j := add(j, 1) } { mstore(add(add(out, 32), shl(5, j)), sload(add(FIRST_LAYER_SLOT, j))) }
        }
    }

    //  ■ ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    //  Collection
    //  ■ ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

    // ━━━━━━━━━━━━━━━━━ Create
    /// @notice a new Face: its own contract, its seed from the block's randomness, the creator and the count
    /// @param artificial in the collectors phase, a piece of Artificial After All the caller owns; otherwise address(0)
    function createFace(address artificial) external payable {
        if (!frozen) revert NotFrozen();
        if (created >= thisMany) revert SoldOut();

        uint256 mintNumber = created + 1;
        _prepareMint(mintNumber, artificial);
        created = mintNumber;

        uint256 seed = uint256(keccak256(abi.encodePacked(block.prevrandao, msg.sender, mintNumber)));

        Face face = new Face(seed, msg.sender);
        isFace[address(face)] = true;

        emit Created(address(face), msg.sender, seed);
    }

    // The artist's 64 Faces are free, and the 64th opens the collectors phase: for one day, a Face costs thisMuch and
    // only the owner of the piece of Artificial After All named in the call may create one (as many as they like); then
    // anyone, at thisMuch.
    function _prepareMint(uint256 mintNumber, address artificial) internal {
        if (mintNumber <= thisForArtist) {
            if (msg.sender != artist) revert NotArtist();
            if (msg.value != 0) revert WrongAmount();
            if (mintNumber == thisForArtist) publicMintAt = block.timestamp + 1 days;
            return;
        }

        if (msg.value != thisMuch) revert WrongAmount();
        if (block.timestamp >= publicMintAt) return;

        if (!artificialAfterAll.isArtificial(artificial)) revert NotArtificialOwner();
        if (IArtificial(artificial).owner() != msg.sender) revert NotArtificialOwner();
    }

    // ━━━━━━━━━━━━━━━━━ Collect
    /// @notice the artist collects the Faces' price
    function collect() external onlyArtist {
        uint256 balance = address(this).balance;
        (bool success,) = artist.call{value: balance}("");
        if (!success) revert TransferFailed();
    }

    // ━━━━━━━━━━━━━━━━━ View
    function name() external pure returns (string memory) {
        return "Face to Face";
    }

    function symbol() external pure returns (string memory) {
        return "FTF";
    }
}
