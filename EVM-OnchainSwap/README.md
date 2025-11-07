# EVM On‑Chain Swap & Liquidity

Production-ready Hardhat project for adding/removing liquidity and swapping ERC‑20 tokens through a DEX router/factory (Uniswap‑V2 compatible).

The repository provides contracts, scripts and tests to interact with a DEX. It is network‑agnostic and can be configured for any EVM testnet/mainnet via environment variables (Sepolia/Goerli/Polygon/BSC/etc.).

## Core Functions (Solidity)

- Add Liquidity
```
function addLiquidity(address tokenA, address tokenB, uint256 amountA, uint256 amountB) external
```
Requirements:
- Caller must approve `amountA` of `tokenA` and `amountB` of `tokenB` to this contract before calling.
Outcome:
- If a pool does not exist, it is created via factory; LP tokens are minted and accounted for.

- Remove Liquidity
```
function removeLiquidity(address tokenA, address tokenB) external
```
Behavior:
- Uses the caller’s LP share tracked by this contract for the `tokenA/tokenB` pair and removes all liquidity on their behalf, sending underlying tokens back to the caller.

- Swap Tokens
```
function swapTokens(address fromToken, address toToken, uint256 amountIn) external
```
Requirements:
- Caller must approve `amountIn` of `fromToken` to this contract.
Outcome:
- Executes a router swap from `fromToken` to `toToken` and sends the output to the caller.

## Project Structure

- `contracts/` — Solidity sources
- `scripts/` — Example deployment/interaction scripts
- `test/` — Unit tests using Hardhat
- `hardhat.config.js` — Network/compiler configuration

## Prerequisites

- Node.js 18+
- NPM or Yarn
- Funded account on your target network (for local fork, not required)

## Setup

1) Install dependencies
```
npm install
```

2) Configure environment
Create a `.env` from `.env.example` and fill the fields:
```
RPC_URL=...
PRIVATE_KEY=...
```
You can add additional named networks in `hardhat.config.js` if needed.

## Common Tasks

- Compile
```
npx hardhat compile
```

- Run tests (local Hardhat or fork as configured)
```
npx hardhat test
```

- Run a script (example)
```
npx hardhat run scripts/<script-name>.js --network <network>
```

## Notes

- The previous README referenced Rinkeby (deprecated). Use Sepolia/Goerli or any supported EVM chain instead by setting `RPC_URL` and `--network`.
- Ensure tokens and the router/factory you point to are Uniswap‑V2 compatible (or adjust the interfaces accordingly).
- Always approve required allowances before calling liquidity or swap functions.

## Troubleshooting

- Mismatched decimals or insufficient allowance/balance are the most common causes of reverts.
- Verify router/factory/token addresses for the selected network.
