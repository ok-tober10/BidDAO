# BidDAO

Supplier Evaluation Protocol with Transparent Bidding, Reputation Scoring, and Multi-Sig Contract Awards

BidDAO is a decentralized procurement protocol deployed on the Stacks blockchain. It enables buyers to post procurement requests on-chain, suppliers to submit verifiable bid proposals, and authorized DAO signers to evaluate, propose, and collectively approve contract awards through a configurable multi-signature process. Supplier reputation scores are maintained entirely on-chain and updated by signers based on real contract outcomes.

---

## Table of Contents

1. [Features](#features)
2. [Technical Specifications](#technical-specifications)
3. [Installation](#installation)
4. [Usage Examples](#usage-examples)
5. [Contract Functions](#contract-functions)
6. [Error Codes](#error-codes)
7. [Deployment Guide](#deployment-guide)
8. [Security Notes](#security-notes)

---

## Features

**Transparent Procurement Requests**
Buyers post procurement requests on-chain with a title, description, budget ceiling, and a block-height deadline. All request data is publicly readable, ensuring full transparency throughout the procurement lifecycle.

**Verifiable Bid Submission**
Suppliers submit bids anchored to a SHA-256 hash of their off-chain proposal document. This links a verifiable commitment to the bid while keeping the full proposal document confidential until evaluation. Each supplier is limited to one bid per request, and bids must not exceed the posted budget.

**On-Chain Reputation Registry**
Every supplier starts with a reputation score of 50 out of 100. Authorized DAO signers can raise or lower scores (within a -100 to +100 delta per update) after contract interactions. Scores are clamped to the 0-100 range and never exceed their bounds. The registry tracks total bids submitted, contracts awarded, and contracts completed per supplier.

**Multi-Signature Award Process**
Contract awards follow a three-step multi-sig process: a signer proposes an award (automatically contributing the first approval), additional signers approve independently, and any signer or the owner may execute the award once the configurable approval threshold is met. Only one award proposal is permitted per procurement request.

**Configurable Approval Threshold**
The contract owner can adjust the number of signer approvals required to execute an award, allowing the protocol to scale governance requirements as the signer set grows.

**Bid Lifecycle Management**
Bids progress through a defined status lifecycle: Active, Under Review, Accepted, Rejected, or Withdrawn. Signers mark bids under review or rejected during evaluation. The winning bid is marked Accepted at execution.

**Request Lifecycle Management**
Requests move through Open, Evaluating, Awarded, and Closed states. Requesters or the contract owner can close a request at any point before it reaches the Awarded or Closed state.

**Permissioned Signer Set**
The contract owner manages a set of authorized DAO signers. Signers can be added or deactivated at any time. Only active signers may evaluate bids, propose awards, approve awards, execute awards, and update supplier reputation.

---

## Technical Specifications

| Property             | Value                                           |
|----------------------|-------------------------------------------------|
| Blockchain           | Stacks                                          |
| Smart Contract Language | Clarity v3                                  |
| Contract File        | `BidDAO_contract/contracts/BidDAO.clar`         |
| Development Framework | Clarinet                                       |
| Test Framework       | Vitest with `vitest-environment-clarinet`        |
| Stacks SDK           | `@stacks/transactions` v7                       |
| Clarinet SDK         | `@hirosystems/clarinet-sdk` v3                  |
| Mainnet RPC          | `https://api.hiro.so`                           |
| Default Approval Threshold | 2 signer approvals                        |
| Initial Supplier Reputation | 50 (scale: 0-100)                       |
| Deployment Fee Rate  | 10 micro-STX per byte (mainnet)                 |

**Status Code Reference**

Procurement Request Status:

| Code | Constant       | Meaning                              |
|------|----------------|--------------------------------------|
| 1    | STATUS-OPEN    | Accepting new bids                   |
| 2    | STATUS-EVALUATING | Bids are under signer review      |
| 3    | STATUS-AWARDED | Contract has been awarded            |
| 4    | STATUS-CLOSED  | Request closed without award         |

Bid Status:

| Code | Constant         | Meaning                            |
|------|------------------|------------------------------------|
| 1    | BID-ACTIVE       | Submitted, awaiting evaluation     |
| 2    | BID-UNDER-REVIEW | Accepted for further consideration |
| 3    | BID-ACCEPTED     | Winning bid, contract executed     |
| 4    | BID-REJECTED     | Rejected by a signer               |
| 5    | BID-WITHDRAWN    | Withdrawn by the supplier          |

Award Status:

| Code | Constant       | Meaning                              |
|------|----------------|--------------------------------------|
| 1    | AWARD-PENDING  | Awaiting sufficient approvals        |
| 2    | AWARD-EXECUTED | Threshold met, award finalized       |

---

## Installation

### Prerequisites

- [Clarinet](https://docs.hiro.so/clarinet/getting-started) v2 or later
- [Node.js](https://nodejs.org/) v18 or later
- npm v9 or later

### Steps

1. Clone the repository:

```bash
git clone <repository-url>
cd BidDAO
```

2. Install JavaScript test dependencies:

```bash
cd BidDAO_contract
npm install
```

3. Verify the Clarity contract compiles without errors:

```bash
clarinet check
```

4. Run the test suite:

```bash
npm test
```

5. To run tests with coverage and cost reporting:

```bash
npm run test:report
```

6. To watch for changes and re-run tests automatically:

```bash
npm run test:watch
```

---

## Usage Examples

The following examples use Clarinet console commands. Replace principal addresses and parameter values as appropriate for your environment.

### 1. Add an Authorized Signer

The contract owner adds a trusted signer to the DAO.

```clarity
(contract-call? .BidDAO add-signer 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ)
```

### 2. Set the Approval Threshold

Require at least 3 approvals before an award can be executed.

```clarity
(contract-call? .BidDAO set-required-approvals u3)
```

### 3. Create a Procurement Request

A buyer posts a request with a budget of 500,000 micro-STX and a deadline at block height 1000.

```clarity
(contract-call? .BidDAO create-procurement-request
  "Cloud Infrastructure Upgrade"
  "Seeking proposals for migrating our data pipeline to a managed cloud service."
  u500000
  u1000)
```

The call returns `(ok u1)` where `u1` is the new request ID.

### 4. Submit a Bid

A supplier submits a bid of 450,000 micro-STX with a SHA-256 hash of their proposal document.

```clarity
(contract-call? .BidDAO submit-bid
  u1
  u450000
  0x3a7bd3e2360a3d29eea436fcfb7e44c735d117c42d1c1835420b6b9942dd4f1b)
```

### 5. Withdraw a Bid

A supplier withdraws their active bid from an open request.

```clarity
(contract-call? .BidDAO withdraw-bid u1)
```

### 6. Evaluate a Bid

An authorized signer marks a supplier's bid as under review (pass `true`) or rejected (pass `false`).

```clarity
(contract-call? .BidDAO evaluate-bid
  u1
  'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE
  true)
```

### 7. Propose a Contract Award

A signer proposes awarding the contract to the supplier with the best bid. The proposer's approval is recorded automatically.

```clarity
(contract-call? .BidDAO propose-award u1 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE)
```

Returns `(ok u1)` where `u1` is the new award ID.

### 8. Approve an Award

A second signer approves the pending award.

```clarity
(contract-call? .BidDAO approve-award u1)
```

Returns `(ok u2)` reflecting the updated approval count.

### 9. Execute an Award

Once the approval threshold is met, any active signer or the owner executes the award.

```clarity
(contract-call? .BidDAO execute-award u1)
```

### 10. Update Supplier Reputation

A signer improves a supplier's reputation score by 10 points and marks a contract as completed.

```clarity
(contract-call? .BidDAO update-supplier-reputation
  'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE
  10
  true)
```

To penalize a supplier by 15 points:

```clarity
(contract-call? .BidDAO update-supplier-reputation
  'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE
  -15
  false)
```

### 11. Read Supplier Reputation

```clarity
(contract-call? .BidDAO get-supplier-reputation 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE)
```

Returns a tuple such as:
```
(some {
  score: u60,
  total-bids: u3,
  awarded-contracts: u1,
  completed-contracts: u1,
  last-updated: u980
})
```

### 12. Read Award Details for a Request

```clarity
(contract-call? .BidDAO get-request-award u1)
```

---

## Contract Functions

### Signer Administration

These functions are restricted to the contract owner.

---

#### `add-signer`

```clarity
(add-signer (new-signer principal)) -> (response bool uint)
```

Adds a new principal to the authorized signer set and increments the signer count. Fails if the principal is already registered as a signer.

| Parameter   | Type      | Description                      |
|-------------|-----------|----------------------------------|
| new-signer  | principal | The Stacks address to authorize  |

Returns: `(ok true)` on success.
Errors: `ERR-NOT-OWNER (u100)`, `ERR-SIGNER-ALREADY-EXISTS (u111)`

---

#### `remove-signer`

```clarity
(remove-signer (signer principal)) -> (response bool uint)
```

Deactivates an existing signer without removing their record. Their historical actions remain intact. Decrements the signer count.

| Parameter | Type      | Description                       |
|-----------|-----------|-----------------------------------|
| signer    | principal | The Stacks address to deactivate  |

Returns: `(ok true)` on success.
Errors: `ERR-NOT-OWNER (u100)`, `ERR-SIGNER-NOT-FOUND (u112)`

---

#### `set-required-approvals`

```clarity
(set-required-approvals (new-threshold uint)) -> (response bool uint)
```

Updates the number of signer approvals required before an award can be executed. The threshold must be greater than zero.

| Parameter     | Type | Description                                |
|---------------|------|--------------------------------------------|
| new-threshold | uint | Minimum approvals required to execute award |

Returns: `(ok true)` on success.
Errors: `ERR-NOT-OWNER (u100)`, `ERR-INVALID-THRESHOLD (u118)`

---

### Procurement Requests

---

#### `create-procurement-request`

```clarity
(create-procurement-request
  (title       (string-ascii 100))
  (description (string-ascii 500))
  (budget      uint)
  (deadline    uint))
-> (response uint uint)
```

Creates a new procurement request in the OPEN state. The deadline must be a future block height. Budget must be greater than zero. Any principal may call this function.

| Parameter   | Type              | Description                                          |
|-------------|-------------------|------------------------------------------------------|
| title       | string-ascii (100) | Short title for the request                         |
| description | string-ascii (500) | Detailed description of what is being procured      |
| budget      | uint              | Maximum acceptable bid amount in micro-STX           |
| deadline    | uint              | Block height after which no new bids are accepted   |

Returns: `(ok request-id)` where `request-id` is the newly assigned identifier.
Errors: `ERR-INVALID-AMOUNT (u106)`, `ERR-DEADLINE-PASSED (u115)`

---

#### `close-request`

```clarity
(close-request (request-id uint)) -> (response bool uint)
```

Transitions a request to the CLOSED state. Only the original requester or the contract owner may call this. Cannot close an already-awarded or already-closed request.

| Parameter  | Type | Description                     |
|------------|------|---------------------------------|
| request-id | uint | The ID of the request to close  |

Returns: `(ok true)` on success.
Errors: `ERR-NOT-AUTHORIZED (u101)`, `ERR-REQUEST-NOT-FOUND (u102)`, `ERR-REQUEST-CLOSED (u103)`

---

### Bidding

---

#### `submit-bid`

```clarity
(submit-bid
  (request-id    uint)
  (amount        uint)
  (proposal-hash (buff 32)))
-> (response bool uint)
```

Submits a bid on an open procurement request. Requirements: the request must be OPEN, the deadline must not have passed, the bid amount must be greater than zero and must not exceed the posted budget, and the caller must not have an existing bid on the same request. If the supplier has no existing reputation entry, one is created with a starting score of 50. The supplier's `total-bids` counter is incremented.

The `proposal-hash` parameter must be a 32-byte SHA-256 hash of the full off-chain proposal document, serving as a tamper-evident commitment.

| Parameter     | Type     | Description                                           |
|---------------|----------|-------------------------------------------------------|
| request-id    | uint     | The procurement request to bid on                    |
| amount        | uint     | Bid amount in micro-STX (must be <= request budget)  |
| proposal-hash | buff(32) | SHA-256 hash of the off-chain proposal document      |

Returns: `(ok true)` on success.
Errors: `ERR-REQUEST-NOT-FOUND (u102)`, `ERR-REQUEST-CLOSED (u103)`, `ERR-INVALID-AMOUNT (u106)`, `ERR-BID-ALREADY-EXISTS (u105)`, `ERR-DEADLINE-PASSED (u115)`

---

#### `withdraw-bid`

```clarity
(withdraw-bid (request-id uint)) -> (response bool uint)
```

Marks the caller's active bid as WITHDRAWN. The request must still be in the OPEN state and the bid must currently be ACTIVE.

| Parameter  | Type | Description                             |
|------------|------|-----------------------------------------|
| request-id | uint | The request from which to withdraw bid  |

Returns: `(ok true)` on success.
Errors: `ERR-BID-NOT-FOUND (u104)`, `ERR-BID-NOT-ACTIVE (u114)`, `ERR-REQUEST-NOT-FOUND (u102)`, `ERR-REQUEST-CLOSED (u103)`

---

### Bid Evaluation

---

#### `evaluate-bid`

```clarity
(evaluate-bid
  (request-id uint)
  (supplier   principal)
  (accepted   bool))
-> (response bool uint)
```

An authorized signer reviews an active bid. Passing `true` transitions the bid to BID-UNDER-REVIEW; passing `false` transitions it to BID-REJECTED. The signer's principal is recorded on the bid as the reviewer. If the request was OPEN, it is transitioned to EVALUATING.

| Parameter  | Type      | Description                                               |
|------------|-----------|-----------------------------------------------------------|
| request-id | uint      | The procurement request containing the bid               |
| supplier   | principal | The supplier whose bid is being evaluated                |
| accepted   | bool      | `true` to mark under-review, `false` to reject           |

Returns: `(ok true)` on success.
Errors: `ERR-NOT-AUTHORIZED (u101)`, `ERR-BID-NOT-FOUND (u104)`, `ERR-REQUEST-NOT-FOUND (u102)`, `ERR-REQUEST-CLOSED (u103)`, `ERR-BID-NOT-ACTIVE (u114)`

---

### Multi-Sig Award Process

---

#### `propose-award`

```clarity
(propose-award
  (request-id        uint)
  (winning-supplier  principal))
-> (response uint uint)
```

An authorized signer proposes awarding the contract to a specific supplier. Only one award proposal per request is permitted. The proposing signer's approval is automatically recorded, initializing the approval count at 1. The winning bid must be ACTIVE or UNDER-REVIEW.

| Parameter        | Type      | Description                                         |
|------------------|-----------|-----------------------------------------------------|
| request-id       | uint      | The procurement request to award                   |
| winning-supplier | principal | The supplier selected to receive the contract award |

Returns: `(ok award-id)` where `award-id` is the newly assigned award identifier.
Errors: `ERR-NOT-AUTHORIZED (u101)`, `ERR-REQUEST-NOT-FOUND (u102)`, `ERR-REQUEST-CLOSED (u103)`, `ERR-BID-NOT-FOUND (u104)`, `ERR-BID-NOT-ACTIVE (u114)`, `ERR-AWARD-ALREADY-EXISTS (u116)`

---

#### `approve-award`

```clarity
(approve-award (award-id uint)) -> (response uint uint)
```

An authorized signer approves a pending award. Each signer may approve only once. Returns the updated approval count.

| Parameter | Type | Description                     |
|-----------|------|---------------------------------|
| award-id  | uint | The award proposal to approve   |

Returns: `(ok new-approval-count)`.
Errors: `ERR-NOT-AUTHORIZED (u101)`, `ERR-AWARD-NOT-FOUND (u107)`, `ERR-ALREADY-APPROVED (u108)`, `ERR-AWARD-ALREADY-EXECUTED (u110)`

---

#### `execute-award`

```clarity
(execute-award (award-id uint)) -> (response bool uint)
```

Executes a pending award once the approval count meets or exceeds the required threshold. Can be called by any active signer or the contract owner. On execution: the award record is finalized with the execution block height, the procurement request transitions to AWARDED, the winning bid transitions to ACCEPTED, and the winning supplier's `awarded-contracts` counter is incremented.

| Parameter | Type | Description                     |
|-----------|------|---------------------------------|
| award-id  | uint | The award proposal to execute   |

Returns: `(ok true)` on success.
Errors: `ERR-NOT-AUTHORIZED (u101)`, `ERR-AWARD-NOT-FOUND (u107)`, `ERR-AWARD-ALREADY-EXECUTED (u110)`, `ERR-INSUFFICIENT-APPROVALS (u109)`

---

### Reputation Management

---

#### `update-supplier-reputation`

```clarity
(update-supplier-reputation
  (supplier    principal)
  (score-delta int)
  (completed   bool))
-> (response uint uint)
```

An authorized signer adjusts a supplier's reputation score by a signed integer delta. The delta must be between -100 and 100. The resulting score is clamped to the 0-100 range. If `completed` is `true`, the supplier's `completed-contracts` counter is incremented.

| Parameter   | Type      | Description                                              |
|-------------|-----------|----------------------------------------------------------|
| supplier    | principal | The supplier whose reputation is being updated          |
| score-delta | int       | Signed adjustment to apply (-100 to 100)                |
| completed   | bool      | Whether to increment the completed-contracts counter    |

Returns: `(ok new-score)`.
Errors: `ERR-NOT-AUTHORIZED (u101)`, `ERR-SUPPLIER-NOT-FOUND (u113)`, `ERR-INVALID-SCORE-DELTA (u117)`

---

### Read-Only Functions

---

#### `get-procurement-request`

```clarity
(get-procurement-request (request-id uint))
-> (optional { title, description, budget, requester, status, deadline, bid-count, created-at })
```

Returns full details of a procurement request, or `none` if not found.

---

#### `get-bid`

```clarity
(get-bid (request-id uint) (supplier principal))
-> (optional { amount, proposal-hash, status, submitted-at, reviewed-by })
```

Returns details of a specific bid identified by request ID and supplier address, or `none` if not found.

---

#### `get-supplier-reputation`

```clarity
(get-supplier-reputation (supplier principal))
-> (optional { score, total-bids, awarded-contracts, completed-contracts, last-updated })
```

Returns the full reputation profile for a supplier, or `none` if the supplier has never interacted with the contract.

---

#### `get-award`

```clarity
(get-award (award-id uint))
-> (optional { request-id, winning-supplier, winning-bid-amount, proposed-by, status, approval-count, proposed-at, executed-at })
```

Returns the details of a contract award record by its ID.

---

#### `get-request-award`

```clarity
(get-request-award (request-id uint))
-> (optional award-record)
```

Resolves the award record associated with a given procurement request, or `none` if no award has been proposed for that request.

---

#### `has-approved-award`

```clarity
(has-approved-award (award-id uint) (signer principal)) -> bool
```

Returns `true` if the given signer has already approved the specified award.

---

#### `is-authorized-signer`

```clarity
(is-authorized-signer (address principal)) -> bool
```

Returns `true` if the given address is currently an active DAO signer.

---

#### `get-required-approvals`

```clarity
(get-required-approvals) -> uint
```

Returns the current minimum approval count required to execute an award.

---

#### `get-signer-count`

```clarity
(get-signer-count) -> uint
```

Returns the total number of currently active signers.

---

#### `get-request-counter`

```clarity
(get-request-counter) -> uint
```

Returns the total number of procurement requests ever created (also the most recent request ID).

---

#### `get-award-counter`

```clarity
(get-award-counter) -> uint
```

Returns the total number of award records ever created (also the most recent award ID).

---

#### `get-contract-owner`

```clarity
(get-contract-owner) -> principal
```

Returns the principal that deployed the contract.

---

## Error Codes

| Code | Constant                    | Description                                              |
|------|-----------------------------|----------------------------------------------------------|
| u100 | ERR-NOT-OWNER               | Caller is not the contract owner                         |
| u101 | ERR-NOT-AUTHORIZED          | Caller is not an authorized active signer                |
| u102 | ERR-REQUEST-NOT-FOUND       | Procurement request does not exist                       |
| u103 | ERR-REQUEST-CLOSED          | Request is in a terminal or incompatible state           |
| u104 | ERR-BID-NOT-FOUND           | Bid does not exist for the given request and supplier    |
| u105 | ERR-BID-ALREADY-EXISTS      | Supplier has already submitted a bid on this request     |
| u106 | ERR-INVALID-AMOUNT          | Amount is zero or exceeds the request budget             |
| u107 | ERR-AWARD-NOT-FOUND         | Award record does not exist                              |
| u108 | ERR-ALREADY-APPROVED        | Signer has already approved this award                   |
| u109 | ERR-INSUFFICIENT-APPROVALS  | Approval count has not reached the required threshold    |
| u110 | ERR-AWARD-ALREADY-EXECUTED  | Award has already been executed                          |
| u111 | ERR-SIGNER-ALREADY-EXISTS   | Principal is already registered as a signer              |
| u112 | ERR-SIGNER-NOT-FOUND        | Signer record does not exist or is already inactive      |
| u113 | ERR-SUPPLIER-NOT-FOUND      | Supplier has no reputation entry on-chain                |
| u114 | ERR-BID-NOT-ACTIVE          | Bid is not in the ACTIVE state required for this action  |
| u115 | ERR-DEADLINE-PASSED         | Block height deadline has already passed                 |
| u116 | ERR-AWARD-ALREADY-EXISTS    | An award proposal already exists for this request        |
| u117 | ERR-INVALID-SCORE-DELTA     | Score delta is outside the allowed -100 to 100 range     |
| u118 | ERR-INVALID-THRESHOLD       | Approval threshold must be greater than zero             |

---

## Deployment Guide

### Local Development (Devnet)

1. Start a local Clarinet development network:

```bash
cd BidDAO_contract
clarinet integrate
```

This launches a local Stacks devnet with pre-funded accounts as configured in `settings/Devnet.toml`.

2. In a separate terminal, open the Clarinet console to interact with the contract:

```bash
clarinet console
```

3. Deploy and call contract functions directly in the console using the examples in the Usage section above.

### Testnet Deployment

1. Configure your deployer account in `BidDAO_contract/settings/Testnet.toml`. Add your testnet mnemonic:

```toml
[network]
name = "testnet"

[accounts.deployer]
mnemonic = "<YOUR TESTNET MNEMONIC HERE>"
```

2. Acquire testnet STX from the [Stacks testnet faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

3. Deploy the contract using Clarinet:

```bash
clarinet deployments apply --devnet
```

Or use the Stacks CLI / Hiro Platform for testnet deployments.

### Mainnet Deployment

1. Configure your deployer account in `BidDAO_contract/settings/Mainnet.toml`:

```toml
[network]
name = "mainnet"
stacks_node_rpc_address = "https://api.hiro.so"
deployment_fee_rate = 10

[accounts.deployer]
mnemonic = "<YOUR PRIVATE MAINNET MNEMONIC HERE>"
```

2. Ensure the deployer account holds sufficient STX to cover deployment fees (fee rate: 10 micro-STX per byte).

3. Deploy using Clarinet or the Hiro Platform.

4. After deployment, perform the initial signer setup by calling `add-signer` for each trusted DAO signer from the deployer account.

5. Set the approval threshold appropriate for your signer set by calling `set-required-approvals`.

**Post-Deployment Checklist**

- [ ] Add at least as many signers as the required approval threshold
- [ ] Verify `get-required-approvals` returns the intended threshold
- [ ] Verify `get-signer-count` reflects the expected number of active signers
- [ ] Verify `get-contract-owner` returns the deployer address
- [ ] Confirm a test procurement request can be created and read back correctly

---

## Security Notes

**Contract Owner Privilege**
The contract owner is set to `tx-sender` at deploy time and cannot be changed after deployment. The owner holds exclusive authority to add and remove signers, adjust the approval threshold, close any request, and execute awards. Use a dedicated, well-secured Stacks wallet for deployment. Consider using a multi-sig wallet as the deployer if your governance model requires it.

**Multi-Sig Award Threshold**
The default approval threshold is 2. Setting the threshold to 1 effectively removes multi-sig protection and allows a single signer to unilaterally execute awards. The threshold should always be at least 2 and, for higher-value procurement, should be sized relative to the active signer count (for example, requiring a majority).

**Immutable Award Proposals**
Once an award is proposed for a request (`propose-award`), no second award can be proposed for the same request (`ERR-AWARD-ALREADY-EXISTS`). Signers should carefully verify the intended winning supplier before proposing. There is no mechanism to cancel or replace a pending award proposal on-chain.

**No On-Chain Fund Escrow**
BidDAO does not hold or transfer STX or tokens on behalf of buyers or suppliers. Bid amounts and budgets are informational parameters used for validation and transparency. Actual payment settlement must occur through a separate mechanism or smart contract invoked after award execution.

**Proposal Hash Integrity**
The 32-byte `proposal-hash` field in each bid is a SHA-256 commitment to an off-chain document. The contract does not verify this hash against any document. Evaluating parties are responsible for independently verifying that the hash in the bid matches the supplier's submitted proposal document before approving an award.

**Signer Deactivation Does Not Invalidate Approvals**
If a signer is removed after they have approved an award, their recorded approval is not revoked. The approval count is not decremented upon signer removal. Governance processes should account for this when managing signer changes during active award cycles.

**Deadline Enforcement**
Bid submission is blocked once the current block height reaches or exceeds the request deadline. However, bid evaluation, award proposal, approval, and execution are not restricted by the deadline and may proceed after bids close.

**Reputation Score Manipulation**
Only authorized signers may update reputation scores. Compromised signer accounts could be used to artificially inflate or deflate scores. Governance over the signer set, including prompt revocation of compromised signers, is the primary defense against this attack vector.

**Clarity Check Analyzer**
The project is configured to run Clarinet's `check_checker` analysis pass, which detects unhandled return values and other common Clarity pitfalls. Run `clarinet check` before any deployment to confirm the contract passes static analysis.
