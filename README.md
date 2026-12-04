# Poker Settlement Contracts

Open-source settlement and chip accounting contracts for a poker tournament platform on Base.

These contracts handle **token balances and transfers only**. The core poker engine, table state machine, and tournament coordinator remain proprietary and off-chain.

## Contracts

| Contract | Standard | Purpose |
|----------|----------|---------|
| `ChipChongParty.sol` | ERC-20 | Play-money chip (`CCP`) with EIP-3009 gasless transfers and a rate-limited faucet |
| `TournamentChips.sol` | ERC-1155 | Per-tournament chip isolation. Operator can batch-mint starting stacks and settle movements |
| `BAFToken.sol` | ERC-20 | Operator-managed ledger with vault debit/credit and audit events |

## Design notes

- Operator / relayer pays gas and executes settlement transactions.
- Tournament chips are isolated by `tokenId` so different events do not share balances.
- No game rules, dealing, or winner determination live on-chain — those stay in the off-chain engine.
- Suitable for verification on BaseScan.

## License

MIT
