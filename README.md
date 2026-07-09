# Skill3 Protocol

> An on-chain prediction market protocol with dual-market architecture — AMM-style dynamic odds and fixed-odds house markets — built on Ethereum (Solidity ^0.8.20).

## Overview

Skill3 Protocol is a decentralized prediction market system that enables users to create, trade, and settle binary-outcome markets on any verifiable real-world event. It features a flexible, extensible architecture built around an abstract base contract that defines the core lifecycle of a prediction market, with two concrete implementations optimized for different use cases:

- **Skill3Core** — A dynamic-odds market (Automated Market Maker style) where odds shift proportionally to the betting volume on each side.
- **Skill3House** — A fixed-odds market where the "house" offers a constant payout multiplier, managing its own risk through pool-imbalance caps.

The protocol includes a comprehensive liquidity provision (dealer) system with NAV-based share accounting, a staking mechanism with tiered fee discounts, a referral program, and dedicated factory contracts for streamlined deployment.

## Architecture

```
Skill3Protocol/
├── sol/                          # Solidity source files
│   ├── skill-base.sol            # Abstract base contract (Skill3Base)
│   ├── skill3-core.sol           # Dynamic-odds market implementation (Skill3Core)
│   ├── skill3-house.sol          # Fixed-odds house market implementation (Skill3House)
│   ├── skill3-core-factory.sol   # Factory for deploying Skill3Core instances
│   ├── skill3-house-factory.sol  # Factory for deploying Skill3House instances
│   └── ERC20Mintable.sol         # Mock ERC20 tokens for testing (USDT, SKILL, etc.)
├── abi/                          # Compiled ABIs and bytecodes
│   ├── erc20-abi.json
│   ├── skill3-core-abi.json
│   ├── skill3-core-factory-abi.json
│   ├── skill3-core-factory-byte.json
│   ├── skill3-house-abi.json
│   ├── skill3-house-factory-abi.json
│   └── skill3-house-factory-byte.json
└── README.md
```

## Core Concepts

### Market Lifecycle

Every market follows a strict state machine:

```
Open → Locked → Closed → Settled
                ↘ Aborted
```

| Phase | Description |
|---|---|
| **Open** | Market is accepting bets. Odds may update dynamically. |
| **Locked** | Betting is closed. A reference `lockValue` is recorded by the operator. |
| **Closed** | An oracle (operator) submits a `resultValue`. Outcome is determined by comparison: `resultValue > lockValue` → **Long wins**, `resultValue < lockValue` → **Short wins**, equal → **Draw**. In case of a Draw, all bets are refunded (net amount). |
| **Settled** | All bets are resolved, base liquidity returned, final rewards accounted. |
| **Aborted** | Market terminated early (no bets placed, or manual abort by operator). Bets are refunded. |

### Two Market Types

#### Skill3Core — Dynamic Odds (AMM-style)

- **Initial Odds:** 2.0 for both sides.
- **Initial Liquidity:** The protocol seeds both sides with `marketInitialAmount` from the pool.
- **Lock Logic:** At lock time, odds are recalculated as `totalPool / sidePool` for each side. A portion of the initial liquidity (`baseLong + baseShort`) is consumed from the global pool.
- **Payout Logic (Close):** The losing side's pool (minus protocol fees) becomes the reward pool. Winners share it proportionally based on their bet's share of the winning side.
- **Fee Distribution (configurable ratios):**
  - `protocolRatio` → protocol treasury
  - `oracleRatio` → oracle rewards
  - `stakedRewardRatio` → SKILL stakers
  - `poolRatio` → returned to the liquidity pool
- **Create Market Risk:** Ensures `totalInitialLiquidity * openMarketCount <= maxAllowedPoolUsage` to prevent pool drain.

#### Skill3House — Fixed Odds

- **Fixed Odds:** Configurable by owner (default 1.8, max < 2.0).
- **No Initial Liquidity:** Base amounts are zero; the house relies on its own pool balance.
- **Lock/Close:** No complex odds recalculation. On close, the house takes `protocolRatio` (default 100%) as fee from the total net pool, and the remainder goes back to the pool.
- **Payout:** Winners are paid `betAmount * odds`, deducted directly from the pool.
- **Risk Management:** Restricts bet sizes so that the imbalance between long and short sides does not exceed a configurable threshold, preventing excessive risk concentration.
- **Staking Disabled:** `requestStake` reverts with `StakeNotAllowed`.

### Token Model

The protocol uses two ERC20 tokens:

| Token | Role | Source |
|---|---|---|
| **Betting Token** (e.g., USDT) | Used for placing bets, depositing as dealer liquidity, and payouts | External (user-provided) |
| **Stake Token** (e.g., SKILL) | Staked by users to unlock tiered fee discounts and earn staking rewards | Protocol's native token |

### Fee System & Tiers

Betting fees are determined by the user's staked amount of the SKILL token:

| Tier | Staking Threshold | Fee Ratio |
|---|---|---|
| Default | 0 | `feeRatio` (default 1%) |
| Bronze | ≥ 1,000 SKILL | `feeRatioBronze` (default 0.9%) |
| Silver | ≥ 5,000 SKILL | `feeRatioSilver` (default 0.75%) |
| Gold | ≥ 25,000 SKILL | `feeRatioGold` (default 0.6%) |
| Diamond | ≥ 100,000 SKILL | `feeRatioDiamond` (default 0.5%) |

Additionally, a referral program allows users to earn a portion (`referralRewardRatio`) of the fees generated by their referred players.

### Liquidity Provision (Dealer System)

Dealers (liquidity providers) deposit betting tokens into the protocol and receive **NAV-based shares**, similar to a fund structure.

- **NAV Price:** Calculated as `poolAmount / totalShares`, denominated in betting token units.
- **Deposit:** A dealer requests a deposit; the operator calls `batchSettleDealers` to mint shares at the current NAV.
- **Withdraw:** A dealer requests to withdraw shares; after settlement, they receive `shares * NAV` minus a withdrawal tax (`withdrawTaxRatio`).
- **Genesis Dealer:** The first dealer initializes the pool with `initializeGenesisDealer`, which sets `totalShares = depositAmount` and establishes the initial NAV.

Dealers earn rewards from the `poolRatio` portion of closed markets' losing-side pools.

### Staking System

Stakers deposit SKILL tokens (or configured stake token) and earn periodic rewards distributed from the `stakedRewardRatio` portion of market settlements.

- **Reward Cycles:** The operator triggers `batchStakersReward` which captures a snapshot of `stakedRewardBalance` and `totalStakedAmount` into a reward cycle. Stakers are rewarded proportionally to their staked amount vs the total.
- **Staker Settlement:** `batchSettleStakers` processes pending stake/unstake requests and updates staker balances.

## Contract Details

### Skill3Base (Abstract)

The abstract base contract `Skill3Base` defines all shared data structures, state variables, events, and the overall market lifecycle. It inherits from OpenZeppelin's `Ownable` and `ReentrancyGuard`.

**Key Data Structures:**

```solidity
struct Market {
    string target;
    string gameType;
    string epoch;
    uint256 lockTime;
    uint256 resultTime;
    MarketStatusData statusData;
    MarketPool pool;
    MarketReward reward;
}

struct MarketPool {
    uint256 betLong;      // Net bet amount on Long side
    uint256 betShort;     // Net bet amount on Short side
    uint256 baseLong;     // Initial liquidity for Long
    uint256 baseShort;    // Initial liquidity for Short
    uint256 totalLong;    // Total Long (base + bets)
    uint256 totalShort;   // Total Short (base + bets)
    uint256 oddsLong;     // Current Long odds (basis points)
    uint256 oddsShort;    // Current Short odds (basis points)
}
```

**Virtual Hooks (must be overridden):**

| Hook | Purpose |
|---|---|
| `_initOdds` | Set initial odds for a new market |
| `_initLiquidity` | Set initial base liquidity amounts |
| `_lockMarketLogic` | Custom logic executed when market locks |
| `_closeMarketLogic` | Custom logic for reward distribution on close |
| `_calculateWinReward` | Calculate individual winning bet payout |
| `_handleWinningBase` | Handle return of base liquidity to pool |
| `_estimateSimulatedOdds` | Estimate what odds would be after a hypothetical bet |
| `_calcCreateMarketRisk` | Validate whether a new market can be created |
| `_calcMakeBetRisk` | Validate whether a specific bet can be placed |

### Skill3Core

- **Odds:** `2 * BASIS_POINTS_UNIT` (2.0) initial, recalculated dynamically at lock.
- **Liquidity:** Seeds `marketInitialAmount` to both sides.
- **Revenue:** Distributes losing pool across protocol, oracle, stakers, pool, and winners.
- **Risk:** Limits total locked liquidity to `(poolAmount * maxInitialAmountRatio) / BASIS_POINTS_UNIT`.

### Skill3House

- **Odds:** Fixed (owner-configurable, default `1.8`).
- **Liquidity:** No seeding (base = 0); house acts as the counterparty.
- **Revenue:** Protocol takes 100% of net pool as fee.
- **Risk:** Ensures pool imbalance does not exceed `maxAllowed = (poolAmount * maxInitialAmountRatio) / BASIS_POINTS_UNIT`.

### Factories

#### Skill3CoreFactory

A minimal factory that deploys `Skill3Core` instances:

```solidity
function deploySkill3Core(
    address _betToken,
    address _stakeToken,
    address _operator,
    address _treasury
) public returns (address);
```

Transfers ownership of the newly created `Skill3Core` to `msg.sender`.

#### Skill3HouseFactory

An extended factory that handles token transfer during deployment and treasury management:

```solidity
function deploySkill3House(
    address _owner,
    address _betToken,
    address _stakeToken,
    address _operator,
    address _treasury
) public returns (address);
```

- Transfers a small amount (1 smallest unit of `_betToken`) from `_owner` to the factory during deployment — this is to validate the token and fund the house.
- Supports `transferTreasury` and `withdrawToken` (only callable by the configured treasury address).

### Roles

| Role | Description |
|---|---|
| **Owner** | Contract owner (from OpenZeppelin Ownable). Can set operators, adjust parameters, and manage tiers. |
| **Operator** | Authorized to create/lock/close/abort/settle markets and process dealer/staker settlements. |
| **Treasury** | Authorized to withdraw protocol fees, oracle fees, and platform fee balances. |
| **Dealer** | Liquidity provider who deposits betting tokens and earns pool rewards. |
| **Staker** | User who stakes SKILL tokens for tiered fee discounts and staking rewards. |
| **Player** | User who places bets on markets. |

### Events

The protocol emits detailed events for every action, including:

- `MarketCreated`, `MarketLocked`, `MarketClosed`, `MarketSettled`, `MarketAborted`
- `BetPlaced`, `BetSettled`
- `DealerDepositRequest`, `DealerWithdrawRequest`, `DealerSettled`, `DealerWithdraw`
- `StakeRequest`, `UnStakeRequest`, `StakerSettled`, `StakerRewardWithdraw`
- `ProtocolWithdraw`, `OracleWithdraw`, `PlatformWithdraw`
- `Referred`, `ReferralRewardEarned`, `ReferralRewardWithdraw`
- `OddsUpdated`, `NavUpdated`, `ParamsUpdated`, `FeeRatioUpdated`, `TierUpdated`

## Getting Started

### Prerequisites

- [Foundry](https://book.getfoundry.sh/) (forge, cast, anvil)
- Solidity ^0.8.20
- Node.js (for ABI management)

### Compilation

```bash
# Using Foundry
forge build

# Or using Hardhat
npx hardhat compile
```

### Deployment

Deploy via the factory contracts:

```solidity
// Deploy Skill3Core
Skill3CoreFactory factory = new Skill3CoreFactory();
address core = factory.deploySkill3Core(betToken, stakeToken, operator, treasury);

// Deploy Skill3House
Skill3HouseFactory houseFactory = new Skill3HouseFactory(treasuryAddress);
address house = houseFactory.deploySkill3House(owner, betToken, stakeToken, operator, treasury);
```

### Testing

```bash
forge test -vvv
```

## Dependencies

- [OpenZeppelin Contracts](https://github.com/OpenZeppelin/openzeppelin-contracts) — Access control, ERC20, SafeERC20, ReentrancyGuard
- Solidity ^0.8.20

## License

This project is licensed under the terms of the [MIT License](LICENSE) (if applicable).
