# ValidatorDAO

A permissionless validator selection protocol built on the Stacks blockchain, featuring STX commitment bonding and slashing-based reputation mechanics governed by a DAO voting layer.

---

## Table of Contents

- [Description](#description)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions Documentation](#contract-functions-documentation)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Description

ValidatorDAO enables any principal to register as a validator by depositing a minimum STX bond into the contract. Active validators accumulate reputation over time through epoch-based accrual. When a validator misbehaves, governance token holders can open a slash proposal, vote on it, and execute it once the voting window has closed. A successful slash deducts a percentage of the validator's bond into a DAO-controlled treasury and reduces their reputation score. Validators whose bond falls below the minimum threshold are automatically deactivated and must top up before they can participate again.

---

## Features

- **Permissionless Validator Registration** - Any principal can register as a validator by depositing the minimum STX bond. No whitelisting or admin approval is required.

- **STX Commitment Bonding** - Validators lock STX into the contract as a security bond. The bond can be increased at any time and is fully withdrawable upon deregistration (subject to any outstanding slashes).

- **Reputation Accrual** - Active validators earn reputation points each epoch. Reputation serves as a record of reliable participation and is penalised by slashing events.

- **DAO Governance with Token-Weighted Voting** - Governance token holders can propose and vote on slash actions. Voting weight is proportional to the voter's governance token balance, ensuring skin-in-the-game governance.

- **Slash Proposals and Execution** - Any governance token holder can open a slash proposal against a registered validator with a stated reason. The proposal runs for a fixed voting window, after which anyone can execute the outcome.

- **Automatic Deactivation** - When a slash reduces a validator's bond below the minimum threshold, the validator is automatically deactivated and must call `increase-bond` and `reactivate-validator` to resume.

- **Slashed Funds Treasury** - Slashed bond amounts accumulate in an on-chain treasury balance controlled by the contract owner, providing a mechanism to fund protocol development or redistribute to stakeholders.

- **Reentrancy-Safe Design** - Bond balances are zeroed and state is updated before any STX transfer, following the checks-effects-interactions pattern to prevent reentrancy attacks.

---

## Technical Specifications

| Parameter | Value |
|---|---|
| Blockchain | Stacks |
| Language | Clarity 3 |
| Epoch | Latest |
| Minimum Bond | 1,000,000 micro-STX (1 STX) |
| Slash Percentage | 20% of current bond per successful proposal |
| Reputation Per Epoch | 10 points |
| Reputation Loss Per Slash | 50 points |
| Proposal Vote Threshold | 500,000 minimum total votes-for to pass |
| Proposal Duration | 1,440 blocks (approximately 10 days at 144 blocks/day) |

### Error Codes

| Code | Constant | Description |
|---|---|---|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks the required permission |
| u101 | ERR-ALREADY-REGISTERED | Principal is already a registered validator |
| u102 | ERR-NOT-REGISTERED | Principal has no validator record |
| u103 | ERR-INSUFFICIENT-BOND | STX balance is below the minimum bond |
| u104 | ERR-VALIDATOR-INACTIVE | Validator is currently deactivated |
| u105 | ERR-PROPOSAL-NOT-FOUND | No proposal exists for the given ID |
| u106 | ERR-PROPOSAL-ALREADY-VOTED | Caller has already voted on this proposal |
| u107 | ERR-PROPOSAL-CLOSED | Proposal has been closed or the voting window has expired |
| u108 | ERR-PROPOSAL-STILL-OPEN | Voting window has not yet closed |
| u109 | ERR-ZERO-AMOUNT | Amount must be greater than zero |
| u110 | ERR-SELF-SLASH | A proposer cannot target themselves |
| u111 | ERR-ALREADY-ACTIVE | Validator is already in an active state |
| u112 | ERR-BOND-BELOW-MIN | Bond is below the minimum required to reactivate |
| u113 | ERR-NO-BOND-TO-WITHDRAW | No bond balance available to withdraw |

### Data Storage

- `validators` map - Stores each validator's bond, reputation, active status, slash count, and registration block height.
- `governance-tokens` map - Tracks governance token balances per principal.
- `slash-proposals` map - Stores all slash proposal metadata including votes, reason, and execution state.
- `proposal-votes` map - Prevents double-voting by recording each principal's vote per proposal.
- `proposal-counter` variable - Auto-incrementing ID for slash proposals.
- `total-validators` variable - Running count of registered validators.
- `treasury-balance` variable - Accumulated micro-STX from executed slashes.

### Testing Framework

| Dependency | Version |
|---|---|
| @hirosystems/clarinet-sdk | ^3.6.0 |
| vitest | ^3.2.4 |
| vitest-environment-clarinet | ^2.3.0 |
| @stacks/transactions | ^7.2.0 |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.x or later
- [Node.js](https://nodejs.org/) v18 or later
- [npm](https://www.npmjs.com/) v9 or later

### Steps

1. Clone the repository:

```bash
git clone <repository-url>
cd ValidatorDAO
```

2. Navigate to the contract directory and install Node.js dependencies:

```bash
cd ValidatorDAO_contract
npm install
```

3. Verify the Clarinet project configuration:

```bash
clarinet check
```

4. Run the test suite:

```bash
npm test
```

5. To run tests with coverage and cost analysis:

```bash
npm run test:report
```

6. To watch for file changes and re-run tests automatically:

```bash
npm run test:watch
```

---

## Usage Examples

The examples below use the Clarinet console. Start it with:

```bash
clarinet console
```

### Registering as a Validator

A principal with at least 1 STX calls `register-validator`. The contract automatically transfers the minimum bond amount from the caller to the contract.

```clarity
(contract-call? .ValidatorDAO register-validator)
```

### Increasing Your Bond

After registration, deposit additional STX to strengthen your bond:

```clarity
(contract-call? .ValidatorDAO increase-bond u5000000)
```

### Accruing Reputation

Active validators call `accrue-reputation` to record an epoch reward. In production, this would be invoked by an authorised keeper or oracle.

```clarity
(contract-call? .ValidatorDAO accrue-reputation)
```

### Deregistering and Withdrawing Bond

To exit the protocol and recover your remaining bond:

```clarity
(contract-call? .ValidatorDAO deregister-validator)
```

The transaction returns the micro-STX amount transferred back to the caller.

### Minting Governance Tokens (Contract Owner Only)

The contract owner distributes governance tokens to participants:

```clarity
(contract-call? .ValidatorDAO mint-governance-tokens 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM u1000000)
```

### Proposing a Slash

Any governance token holder can open a slash proposal against a misbehaving validator:

```clarity
(contract-call? .ValidatorDAO propose-slash
  'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG
  "Double-signed block at height 12345")
```

The function returns the new proposal ID on success.

### Voting on a Slash Proposal

Governance token holders vote for or against an open proposal. Pass `true` to support the slash or `false` to oppose it:

```clarity
(contract-call? .ValidatorDAO vote-on-proposal u1 true)
```

### Executing a Slash Proposal

After the 1,440-block voting window has closed, anyone can execute the proposal:

```clarity
(contract-call? .ValidatorDAO execute-slash-proposal u1)
```

The return value indicates whether the slash was applied and provides the resulting bond and reputation values.

### Reactivating a Deactivated Validator

After topping up the bond to at least the minimum, a deactivated validator can reactivate:

```clarity
;; First increase the bond if needed
(contract-call? .ValidatorDAO increase-bond u1000000)

;; Then reactivate
(contract-call? .ValidatorDAO reactivate-validator)
```

### Reading Validator Information

```clarity
;; Get full validator record
(contract-call? .ValidatorDAO get-validator 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Check whether a validator is active
(contract-call? .ValidatorDAO is-validator-active 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Get DAO-level statistics
(contract-call? .ValidatorDAO get-dao-stats)

;; Preview slash amount for a given bond
(contract-call? .ValidatorDAO preview-slash-amount u5000000)
```

---

## Contract Functions Documentation

### Public Functions

---

#### `register-validator`

Registers the calling principal as a validator by transferring the minimum bond to the contract.

- **Parameters:** none
- **Returns:** `(ok true)` on success
- **Errors:** `ERR-ALREADY-REGISTERED`, `ERR-INSUFFICIENT-BOND`
- **Effect:** Creates a validator entry with zero reputation and `active: true`. Increments `total-validators`.

---

#### `increase-bond (amount uint)`

Deposits additional micro-STX into the caller's existing bond.

- **Parameters:**
  - `amount` - micro-STX to add (must be greater than zero)
- **Returns:** `(ok true)` on success
- **Errors:** `ERR-NOT-REGISTERED`, `ERR-ZERO-AMOUNT`

---

#### `reactivate-validator`

Restores `active: true` for a deactivated validator whose bond is at or above the minimum.

- **Parameters:** none
- **Returns:** `(ok true)` on success
- **Errors:** `ERR-NOT-REGISTERED`, `ERR-ALREADY-ACTIVE`, `ERR-BOND-BELOW-MIN`

---

#### `deregister-validator`

Deactivates the caller's validator record and returns the full remaining bond to the caller.

- **Parameters:** none
- **Returns:** `(ok bond-amount)` - the micro-STX returned
- **Errors:** `ERR-NOT-REGISTERED`, `ERR-NO-BOND-TO-WITHDRAW`
- **Effect:** Sets `active: false` and `bond: 0` before transferring STX. Decrements `total-validators`.

---

#### `accrue-reputation`

Awards `REPUTATION-PER-EPOCH` (10) reputation points to the calling active validator.

- **Parameters:** none
- **Returns:** `(ok new-reputation-score)`
- **Errors:** `ERR-NOT-REGISTERED`, `ERR-VALIDATOR-INACTIVE`

---

#### `mint-governance-tokens (recipient principal) (amount uint)`

Mints governance tokens for a recipient. Restricted to the contract owner.

- **Parameters:**
  - `recipient` - the principal to receive tokens
  - `amount` - token units to mint (must be greater than zero)
- **Returns:** `(ok new-balance)`
- **Errors:** `ERR-NOT-AUTHORIZED`, `ERR-ZERO-AMOUNT`

---

#### `propose-slash (target principal) (reason (string-ascii 256))`

Opens a slash proposal against a registered validator. The caller must hold governance tokens and cannot target themselves.

- **Parameters:**
  - `target` - the validator principal to be slashed
  - `reason` - ASCII string (up to 256 characters) describing the misconduct
- **Returns:** `(ok proposal-id)` - the ID of the newly created proposal
- **Errors:** `ERR-NOT-AUTHORIZED`, `ERR-SELF-SLASH`, `ERR-NOT-REGISTERED`

---

#### `vote-on-proposal (proposal-id uint) (support bool)`

Casts a token-weighted vote on an open slash proposal. Each principal may vote once per proposal.

- **Parameters:**
  - `proposal-id` - the numeric ID of the proposal
  - `support` - `true` to vote for the slash, `false` to vote against
- **Returns:** `(ok voting-weight)` - the number of votes cast
- **Errors:** `ERR-PROPOSAL-NOT-FOUND`, `ERR-PROPOSAL-CLOSED`, `ERR-PROPOSAL-ALREADY-VOTED`, `ERR-NOT-AUTHORIZED`

---

#### `execute-slash-proposal (proposal-id uint)`

Finalises a slash proposal after its voting window has expired. Applies the slash if `votes-for >= PROPOSAL-VOTE-THRESHOLD` and `votes-for > votes-against`.

- **Parameters:**
  - `proposal-id` - the numeric ID of the proposal
- **Returns:** `(ok { slashed: bool, slash-amount: uint, new-bond: uint, new-reputation: uint })`
- **Errors:** `ERR-PROPOSAL-NOT-FOUND`, `ERR-PROPOSAL-CLOSED`, `ERR-PROPOSAL-STILL-OPEN`, `ERR-NOT-REGISTERED`
- **Effect (slash applied):** Deducts 20% of bond, reduces reputation by 50 points, moves slashed STX to treasury, deactivates validator if bond falls below minimum.

---

#### `withdraw-treasury (amount uint) (recipient principal)`

Transfers accumulated slash funds from the treasury to a recipient. Restricted to the contract owner.

- **Parameters:**
  - `amount` - micro-STX to withdraw (must be greater than zero and not exceed current treasury balance)
  - `recipient` - the principal to receive the funds
- **Returns:** `(ok amount)`
- **Errors:** `ERR-NOT-AUTHORIZED`, `ERR-INSUFFICIENT-BOND`, `ERR-ZERO-AMOUNT`

---

### Read-Only Functions

---

#### `get-validator (addr principal)`

Returns the full validator record for the given principal, or `none` if not registered.

- **Returns:** `(optional { bond: uint, reputation: uint, active: bool, slash-count: uint, registered-at: uint })`

---

#### `get-proposal (proposal-id uint)`

Returns the full slash proposal record for the given ID, or `none` if not found.

- **Returns:** `(optional { proposer, target, reason, votes-for, votes-against, created-at, closed, executed })`

---

#### `get-vote (proposal-id uint) (voter principal)`

Returns the vote record for a specific voter on a specific proposal, or `none` if no vote has been cast.

- **Returns:** `(optional { voted: bool, weight: uint, support: bool })`

---

#### `get-governance-balance (holder principal)`

Returns the governance token balance of the given principal.

- **Returns:** `uint`

---

#### `get-dao-stats`

Returns aggregate statistics for the DAO.

- **Returns:** `{ total-validators: uint, proposal-count: uint, treasury-balance: uint }`

---

#### `is-validator-active (addr principal)`

Returns a boolean indicating whether the given principal is a currently active validator.

- **Returns:** `bool`

---

#### `preview-slash-amount (bond uint)`

Computes the micro-STX amount that would be slashed from a given bond value (20% of input).

- **Returns:** `uint`

---

## Deployment Guide

### Local Deployment with Clarinet

1. Confirm the contract passes all checks:

```bash
cd ValidatorDAO_contract
clarinet check
```

2. Launch a local Clarinet console to interact with the deployed contract:

```bash
clarinet console
```

3. Run the full test suite before deploying:

```bash
npm test
```

### Testnet Deployment

1. Ensure you have a funded Stacks testnet wallet. Testnet STX can be obtained from the [Stacks faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

2. Configure your deployer account in `settings/Devnet.toml` (or the appropriate environment file inside the `settings/` directory).

3. Deploy to testnet using the Clarinet CLI:

```bash
clarinet deployments apply --testnet
```

4. Verify the deployment on the [Stacks Explorer (testnet)](https://explorer.hiro.so/?chain=testnet) by searching for your contract address.

5. Mint initial governance tokens to the DAO participants using the `mint-governance-tokens` function from the deployer address.

### Mainnet Deployment

1. Audit the contract thoroughly before mainnet deployment. Review all error paths, overflow conditions, and STX transfer logic.

2. Configure your mainnet deployer wallet in `settings/Mainnet.toml`.

3. Deploy using:

```bash
clarinet deployments apply --mainnet
```

4. After deployment, immediately:
   - Verify the contract on the [Stacks Explorer (mainnet)](https://explorer.hiro.so/).
   - Confirm the `CONTRACT-OWNER` constant resolved to the intended deployer address (it is set at deploy time from `tx-sender`).
   - Distribute governance tokens to initial participants.

> **Note:** `CONTRACT-OWNER` is fixed at deployment time as the `tx-sender` constant. It cannot be changed after the contract is deployed. Ensure the deployer key is stored securely.

---

## Security Notes

### Contract Owner Privileges

The `CONTRACT-OWNER` constant is set once at deployment time and cannot be updated. The contract owner can:

- Mint governance tokens for any principal.
- Withdraw any amount from the treasury.

These are high-privilege operations. The deployer key must be protected with the same care as a multisig administrator key. Consider using a multisig wallet or a dedicated hardware key for mainnet deployments.

### Reentrancy Protection

Bond balances and active status are updated in state before any STX transfer is initiated. This follows the checks-effects-interactions pattern and prevents reentrancy attacks where a malicious contract could re-enter during a transfer.

### Governance Token Centralisation

The current design grants the contract owner exclusive minting rights for governance tokens. This creates a centralisation risk: the owner controls the distribution of voting power. Consider implementing a transparent, public token distribution schedule or transitioning minting authority to a community multisig after the initial distribution.

### Proposal Threshold and Duration

The `PROPOSAL-VOTE-THRESHOLD` of 500,000 and `PROPOSAL-DURATION` of 1,440 blocks are hard-coded constants and cannot be changed after deployment. Carefully calibrate these values against the expected total governance token supply before deploying to mainnet. If the circulating token supply is too low relative to the threshold, slash proposals may never reach quorum.

### Self-Slash Prevention

The `propose-slash` function explicitly prevents a caller from proposing a slash against themselves, avoiding a trivial self-exploitation vector.

### Double-Vote Prevention

The `proposal-votes` map stores a record keyed by `(proposal-id, voter)`. Before recording any vote the contract asserts that no entry exists for that pair, preventing any principal from voting more than once on the same proposal.

### Bond Precision

All STX values in this contract are expressed in micro-STX (1 STX = 1,000,000 micro-STX). Callers and integrators must account for this when constructing transactions. Passing STX-denominated values instead of micro-STX will result in transfers far below the intended amounts.

### Slash Execution is Permissionless

Once the voting window expires, any principal can call `execute-slash-proposal`. This design ensures proposals cannot be indefinitely blocked by inaction, but it also means execution is not restricted to governance participants. This is intentional and consistent with permissionless protocol design.

### No Proposal Cancellation

There is no mechanism to cancel a slash proposal once it has been opened. All proposals run to completion and are executed by whoever calls `execute-slash-proposal` after the window closes.

### Clarity Version

The contract targets Clarity 3 with the `latest` epoch setting. Ensure your deployment tooling and node software support this version before deploying to any network.
