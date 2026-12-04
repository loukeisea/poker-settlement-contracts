// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/**
 * @title Chip Chong Party ($CCP)
 * @notice Play-money ERC-20 poker chip on Base Mainnet with EIP-3009 gasless
 *         transferWithAuthorization and a rate-limited relayer faucet.
 */
contract ChipChongParty {
    string public constant name = "Chip Chong Party";
    string public constant symbol = "CCP";
    uint8 public constant decimals = 6;
    string public constant version = "1";

    uint256 public totalSupply;
    address public owner;

    uint256 public constant FAUCET_AMOUNT = 100 * 10 ** 6; // 100 CCP
    uint256 public constant FAUCET_COOLDOWN = 24 hours;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => mapping(bytes32 => bool)) private _authorizationStates;
    mapping(address => uint256) public lastFaucetAt;

    bytes32 public constant EIP712_DOMAIN_TYPEHASH = keccak256(
        "EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"
    );
    bytes32 public constant TRANSFER_WITH_AUTHORIZATION_TYPEHASH = keccak256(
        "TransferWithAuthorization(address from,address to,uint256 value,uint256 validAfter,uint256 validBefore,bytes32 nonce)"
    );

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event AuthorizationUsed(address indexed authorizer, bytes32 indexed nonce);
    event FaucetClaimed(address indexed to, uint256 amount);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    modifier onlyOwner() {
        require(msg.sender == owner, "CCP: not owner");
        _;
    }

    constructor() {
        owner = msg.sender;
        emit OwnershipTransferred(address(0), msg.sender);
    }

    function DOMAIN_SEPARATOR() public view returns (bytes32) {
        return keccak256(
            abi.encode(
                EIP712_DOMAIN_TYPEHASH,
                keccak256(bytes(name)),
                keccak256(bytes(version)),
                block.chainid,
                address(this)
            )
        );
    }

    function authorizationState(address authorizer, bytes32 nonce) external view returns (bool) {
        return _authorizationStates[authorizer][nonce];
    }

    function transfer(address to, uint256 value) external returns (bool) {
        _transfer(msg.sender, to, value);
        return true;
    }

    function approve(address spender, uint256 value) external returns (bool) {
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            require(allowed >= value, "CCP: insufficient allowance");
            unchecked {
                allowance[from][msg.sender] = allowed - value;
            }
        }
        _transfer(from, to, value);
        return true;
    }

    /**
     * @notice EIP-3009 gasless transfer signed off-chain by `from` via MetaMask eth_signTypedData_v4.
     */
    function transferWithAuthorization(
        address from,
        address to,
        uint256 value,
        uint256 validAfter,
        uint256 validBefore,
        bytes32 nonce,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external {
        require(block.timestamp > validAfter, "CCP: auth not yet valid");
        require(block.timestamp < validBefore, "CCP: auth expired");
        require(!_authorizationStates[from][nonce], "CCP: auth already used");

        bytes32 structHash = keccak256(
            abi.encode(
                TRANSFER_WITH_AUTHORIZATION_TYPEHASH,
                from,
                to,
                value,
                validAfter,
                validBefore,
                nonce
            )
        );
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR(), structHash));

        // Guard against signature malleability (secp256k1n/2)
        require(
            uint256(s) <= 0x7FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF5D576E7357A4501DDFE92F46681B20A0,
            "CCP: invalid signature s"
        );
        require(v == 27 || v == 28, "CCP: invalid signature v");

        address recovered = ecrecover(digest, v, r, s);
        require(recovered != address(0) && recovered == from, "CCP: invalid signature");

        _authorizationStates[from][nonce] = true;
        emit AuthorizationUsed(from, nonce);
        _transfer(from, to, value);
    }

    /**
     * @notice Gasless faucet: Relayer (owner) mints 100 CCP to a player once every 24 hours.
     */
    function faucetMint(address to) external onlyOwner {
        require(to != address(0), "CCP: zero address");
        uint256 last = lastFaucetAt[to];
        require(last == 0 || block.timestamp >= last + FAUCET_COOLDOWN, "CCP: faucet cooldown");
        lastFaucetAt[to] = block.timestamp;
        _mint(to, FAUCET_AMOUNT);
        emit FaucetClaimed(to, FAUCET_AMOUNT);
    }

    /**
     * @notice Admin mint for AI house bankroll or special awards.
     */
    function mint(address to, uint256 value) external onlyOwner {
        _mint(to, value);
    }

    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "CCP: zero owner");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    function _transfer(address from, address to, uint256 value) internal {
        require(from != address(0) && to != address(0), "CCP: zero address");
        uint256 bal = balanceOf[from];
        require(bal >= value, "CCP: insufficient balance");
        unchecked {
            balanceOf[from] = bal - value;
            balanceOf[to] += value;
        }
        emit Transfer(from, to, value);
    }

    function _mint(address to, uint256 value) internal {
        require(to != address(0), "CCP: zero address");
        totalSupply += value;
        unchecked {
            balanceOf[to] += value;
        }
        emit Transfer(address(0), to, value);
    }
}
