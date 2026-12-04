// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// @title BAFToken — Standard ERC-20 Token with Operator-Managed Vault for Bet Against Friends & Minimal Hold'em
/// @notice Zero external dependencies. Every user holds real ERC-20 balances at their own address,
///         while the single backend Operator wallet pays all gas for seamless UX.
contract BAFToken {
    string public constant name = "BAF Token";
    string public constant symbol = "BAF";
    uint8 public constant decimals = 18;

    uint256 public totalSupply;
    address public owner;
    address public operator;
    address public vault;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    // Standard ERC-20 events
    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    // Rich audit event for off-chain indexers & BaseScan readability
    event LedgerRecorded(
        address indexed user,
        int256 delta,
        string entryType,
        string refId
    );

    modifier onlyOwner() {
        require(msg.sender == owner, "BAF: caller is not owner");
        _;
    }

    modifier onlyOperator() {
        require(msg.sender == operator || msg.sender == owner, "BAF: caller is not operator");
        _;
    }

    constructor(address _operator, address _vault) {
        require(_operator != address(0) && _vault != address(0), "BAF: zero address");
        owner = msg.sender;
        operator = _operator;
        vault = _vault;
    }

    function setOperator(address _operator) external onlyOwner {
        require(_operator != address(0), "BAF: zero address");
        operator = _operator;
    }

    // ---- Standard ERC-20 Functions ----

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            require(allowed >= amount, "BAF: insufficient allowance");
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        return true;
    }

    // ---- Operator-Managed Ledger Functions (Gas paid by Operator!) ----

    /// @notice Mint initial or bonus BAF tokens directly to a friend's address
    function operatorMint(
        address to,
        uint256 amount,
        string calldata entryType,
        string calldata refId
    ) external onlyOperator {
        _mint(to, amount);
        emit LedgerRecorded(to, int256(amount), entryType, refId);
    }

    /// @notice Debit tokens from a friend's wallet into the House Vault (e.g. POKER_BUYIN, BET_STAKE, MARKET_LOCK)
    function operatorDebit(
        address user,
        uint256 amount,
        string calldata entryType,
        string calldata refId
    ) external onlyOperator {
        _transfer(user, vault, amount);
        emit LedgerRecorded(user, -int256(amount), entryType, refId);
    }

    /// @notice Credit tokens from the House Vault back to a friend's wallet (e.g. POKER_CASHOUT, PAYOUT, REFUND).
    ///         If the vault has less than `amount` (e.g. human won chips from AI bots), mints the difference transparently.
    function operatorCredit(
        address user,
        uint256 amount,
        string calldata entryType,
        string calldata refId
    ) external onlyOperator {
        uint256 vaultBal = balanceOf[vault];
        if (vaultBal >= amount) {
            _transfer(vault, user, amount);
        } else {
            if (vaultBal > 0) {
                _transfer(vault, user, vaultBal);
            }
            _mint(user, amount - vaultBal);
        }
        emit LedgerRecorded(user, int256(amount), entryType, refId);
    }

    // ---- Internal Helpers ----

    function _transfer(address from, address to, uint256 amount) internal {
        require(from != address(0) && to != address(0), "BAF: zero address");
        require(balanceOf[from] >= amount, "BAF: insufficient balance");
        unchecked {
            balanceOf[from] -= amount;
            balanceOf[to] += amount;
        }
        emit Transfer(from, to, amount);
    }

    function _mint(address to, uint256 amount) internal {
        require(to != address(0), "BAF: zero address");
        totalSupply += amount;
        unchecked {
            balanceOf[to] += amount;
        }
        emit Transfer(address(0), to, amount);
    }
}
