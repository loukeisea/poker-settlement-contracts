// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title TournamentChips (ERC-1155)
/// @notice Isolates each poker tournament's in-game chip supply under its own ERC-1155 tokenId.
///         Custodial tournament wallets hold zero ETH; the authorized operator/relayer mints
///         initial stacks and settles eliminations / table moves in a single batched tx.
contract TournamentChips {
    address public owner;
    address public operator;
    string private _baseUri;

    // tokenId => account => balance
    mapping(uint256 => mapping(address => uint256)) private _balances;
    // account => operator => approved
    mapping(address => mapping(address => bool)) private _operatorApprovals;
    // tokenId => totalSupply
    mapping(uint256 => uint256) public totalSupply;

    event TransferSingle(address indexed operator, address indexed from, address indexed to, uint256 id, uint256 value);
    event TransferBatch(address indexed operator, address indexed from, address indexed to, uint256[] ids, uint256[] values);
    event ApprovalForAll(address indexed account, address indexed operator, bool approved);
    event OperatorUpdated(address indexed previousOperator, address indexed newOperator);

    modifier onlyOwner() {
        require(msg.sender == owner, "TC: not owner");
        _;
    }

    modifier onlyOperator() {
        require(msg.sender == operator || msg.sender == owner, "TC: not operator");
        _;
    }

    constructor(string memory baseUri_) {
        owner = msg.sender;
        operator = msg.sender;
        _baseUri = baseUri_;
    }

    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return
            interfaceId == 0x01ffc9a7 || // ERC165
            interfaceId == 0xd9b67a26 || // ERC1155
            interfaceId == 0x0e89341c;   // ERC1155MetadataURI
    }

    function uri(uint256) external view returns (string memory) {
        return _baseUri;
    }

    function setOperator(address newOperator) external onlyOwner {
        require(newOperator != address(0), "TC: zero operator");
        emit OperatorUpdated(operator, newOperator);
        operator = newOperator;
    }

    function balanceOf(address account, uint256 id) public view returns (uint256) {
        require(account != address(0), "TC: zero address");
        return _balances[id][account];
    }

    function balanceOfBatch(address[] calldata accounts, uint256[] calldata ids)
        external
        view
        returns (uint256[] memory batchBalances)
    {
        require(accounts.length == ids.length, "TC: length mismatch");
        batchBalances = new uint256[](accounts.length);
        for (uint256 i = 0; i < accounts.length; i++) {
            batchBalances[i] = balanceOf(accounts[i], ids[i]);
        }
    }

    function setApprovalForAll(address op, bool approved) external {
        require(msg.sender != op, "TC: self approval");
        _operatorApprovals[msg.sender][op] = approved;
        emit ApprovalForAll(msg.sender, op, approved);
    }

    function isApprovedForAll(address account, address op) public view returns (bool) {
        return _operatorApprovals[account][op];
    }

    function safeTransferFrom(address from, address to, uint256 id, uint256 amount, bytes calldata) external {
        require(from == msg.sender || isApprovedForAll(from, msg.sender), "TC: not authorized");
        _transfer(from, to, id, amount);
    }

    function safeBatchTransferFrom(
        address from,
        address to,
        uint256[] calldata ids,
        uint256[] calldata amounts,
        bytes calldata
    ) external {
        require(from == msg.sender || isApprovedForAll(from, msg.sender), "TC: not authorized");
        require(ids.length == amounts.length, "TC: length mismatch");
        require(to != address(0), "TC: zero recipient");
        for (uint256 i = 0; i < ids.length; i++) {
            uint256 id = ids[i];
            uint256 amount = amounts[i];
            uint256 bal = _balances[id][from];
            require(bal >= amount, "TC: insufficient balance");
            unchecked {
                _balances[id][from] = bal - amount;
                _balances[id][to] += amount;
            }
        }
        emit TransferBatch(msg.sender, from, to, ids, amounts);
    }

    /// @notice Mints `amountEach` of `id` to every custodial wallet in `wallets` in one tx.
    function mintTournament(uint256 id, address[] calldata wallets, uint256 amountEach) external onlyOperator {
        require(wallets.length > 0 && amountEach > 0, "TC: invalid mint");
        uint256 minted = 0;
        for (uint256 i = 0; i < wallets.length; i++) {
            address w = wallets[i];
            require(w != address(0), "TC: zero wallet");
            _balances[id][w] += amountEach;
            minted += amountEach;
            emit TransferSingle(msg.sender, address(0), w, id, amountEach);
        }
        totalSupply[id] += minted;
    }

    /// @notice Atomically settles chip movements (e.g. bust/table merge/final win) for tournament `id`.
    function batchSettle(
        uint256 id,
        address[] calldata froms,
        address[] calldata tos,
        uint256[] calldata amounts
    ) external onlyOperator {
        require(froms.length == tos.length && froms.length == amounts.length, "TC: length mismatch");
        for (uint256 i = 0; i < froms.length; i++) {
            if (amounts[i] == 0 || froms[i] == tos[i]) continue;
            _transfer(froms[i], tos[i], id, amounts[i]);
        }
    }

    function _transfer(address from, address to, uint256 id, uint256 amount) internal {
        require(to != address(0), "TC: zero recipient");
        uint256 bal = _balances[id][from];
        require(bal >= amount, "TC: insufficient balance");
        unchecked {
            _balances[id][from] = bal - amount;
            _balances[id][to] += amount;
        }
        emit TransferSingle(msg.sender, from, to, id, amount);
    }
}
