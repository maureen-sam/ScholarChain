# ScholarChain

Research publication governance with multi-reviewer consensus and delegation support for paper selection.

ScholarChain is a decentralised smart contract deployed on the Stacks blockchain that governs the selection of academic research papers. Authors submit papers on-chain; a configurable panel of reviewers votes to accept or reject each submission. Voting power can be delegated between reviewers, and a paper's outcome is finalised automatically once a configurable quorum is reached.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions Documentation](#contract-functions-documentation)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

- **Open Paper Submission** - Any principal (wallet address) may submit a research paper by providing a title and a SHA-256 content hash that anchors the off-chain document to the chain.
- **Multi-Reviewer Consensus** - The contract owner maintains a registry of active reviewers. A paper is finalised only when a configurable quorum of accept or reject votes is reached.
- **Configurable Quorum** - Accept and reject quorums are set independently by the contract owner and can be updated at any time, allowing governance parameters to evolve as the reviewer panel grows.
- **Vote Delegation** - A reviewer may delegate their voting power to another active reviewer. The delegate votes on behalf of both principals, and the system prevents double-counting by recording the vote under the delegate's address.
- **Delegation Revocation** - Delegation can be revoked at any time, returning direct voting rights to the delegator.
- **Automatic Finalisation** - When a paper's vote tally crosses the required quorum, its status is updated atomically within the same transaction that cast the deciding vote; no separate finalisation call is needed.
- **Immutable Submission Record** - Each paper stores the submitting author's address, title, SHA-256 content hash, block height of submission, and current vote tallies on-chain.
- **Transparency** - All paper details, governance configuration, reviewer status, delegations, and individual votes are readable through public read-only functions.

---

## Technical Specifications

| Property | Value |
|---|---|
| Blockchain | Stacks |
| Language | Clarity 3 |
| Epoch | Latest (Stacks 3.x) |
| Contract name | `ScholarChain` |
| Project name | `ScholarChain_contract` |
| Default accept quorum | 3 votes |
| Default reject quorum | 3 votes |
| Maximum title length | 128 ASCII characters |
| Content hash format | 32-byte buffer (SHA-256) |
| Paper status values | `0` = Open, `1` = Accepted, `2` = Rejected |

### Data Structures

**papers map** (`uint` -> record)

| Field | Type | Description |
|---|---|---|
| `author` | `principal` | Address that submitted the paper |
| `title` | `string-ascii 128` | Human-readable paper title |
| `content-hash` | `buff 32` | SHA-256 hash of the off-chain document |
| `status` | `uint` | Current paper status (0/1/2) |
| `accept-votes` | `uint` | Running count of accept votes |
| `reject-votes` | `uint` | Running count of reject votes |
| `submitted-at` | `uint` | Stacks block height at submission time |

**votes map** (`{paper-id: uint, voter: principal}` -> `bool`)

Stores the effective voter's decision for each paper. `true` indicates an accept vote; `false` indicates a reject vote.

**delegations map** (`principal` -> `principal`)

Maps a delegator's address to the address of their chosen delegate.

**reviewers map** (`principal` -> `bool`)

Registry of active reviewer addresses.

### Error Codes

| Code | Constant | Meaning |
|---|---|---|
| `u100` | `ERR-NOT-OWNER` | Caller is not the contract owner |
| `u101` | `ERR-NOT-REVIEWER` | Caller or target is not a registered reviewer |
| `u102` | `ERR-ALREADY-REVIEWER` | Address is already in the reviewer registry |
| `u103` | `ERR-PAPER-NOT-FOUND` | No paper exists with the given ID |
| `u104` | `ERR-ALREADY-VOTED` | The effective voter has already voted on this paper |
| `u105` | `ERR-PAPER-CLOSED` | Paper has already been accepted or rejected |
| `u106` | `ERR-INVALID-QUORUM` | Quorum value must be at least 1 |
| `u107` | `ERR-SELF-DELEGATE` | A reviewer cannot delegate to themselves |
| `u108` | `ERR-DELEGATE-NOT-REVIEWER` | Delegate target is not an active reviewer |
| `u109` | `ERR-NO-DELEGATION` | Caller has no active delegation to revoke |
| `u110` | `ERR-INVALID-TITLE` | Title must be a non-empty string |
| `u111` | `ERR-INVALID-HASH` | Content hash must be exactly 32 bytes |

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) v18 or later
- [Clarinet](https://docs.hiro.so/stacks/clarinet) v2 or later (Hiro's Clarity development tool)

Install Clarinet via Homebrew (macOS/Linux):

```bash
brew install clarinet
```

Or via the installer script:

```bash
curl -sL https://github.com/hirosystems/clarinet/releases/latest/download/clarinet-linux-x64.tar.gz | tar xz
sudo mv clarinet /usr/local/bin
```

### Clone and Set Up

```bash
git clone <repository-url>
cd ScholarChain/ScholarChain_contract

# Install Node.js test dependencies
npm install
```

### Verify the Setup

```bash
clarinet check
```

A successful check produces no errors and confirms the contract compiles cleanly under Clarity 3 analysis rules.

---

## Usage Examples

The examples below use `clarinet console` (a Clarity REPL) or the Clarinet JS SDK in tests. In production, calls are made through a Stacks wallet or the Stacks.js library.

### Clarinet Console Quickstart

```bash
cd ScholarChain/ScholarChain_contract
clarinet console
```

#### Add a reviewer

```clarity
(contract-call? .ScholarChain add-reviewer 'ST1REVIEWER000000000000000000000000ADDR)
;; (ok true)
```

#### Submit a paper

```clarity
;; The content-hash must be a 32-byte buffer representing the SHA-256 of the document.
(contract-call? .ScholarChain submit-paper
    "Decentralised Identity in Academic Publishing"
    0x4a5f6b7c8d9e0f1a2b3c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a)
;; (ok u1)   <- paper-id 1
```

#### Cast a vote

```clarity
;; Vote to accept paper u1
(contract-call? .ScholarChain cast-vote u1 true)
;; (ok u0)  <- paper still open

;; Vote to reject paper u1
(contract-call? .ScholarChain cast-vote u1 false)
;; (ok u0)  <- paper still open
```

#### Delegate voting power

```clarity
;; Reviewer A delegates to Reviewer B
(contract-call? .ScholarChain delegate-vote 'ST1REVIEWERB00000000000000000000000ADDR)
;; (ok true)
```

#### Revoke a delegation

```clarity
(contract-call? .ScholarChain revoke-delegation)
;; (ok true)
```

#### Read paper details

```clarity
(contract-call? .ScholarChain get-paper u1)
;; (some {author: ST..., title: "...", content-hash: 0x..., status: u0,
;;         accept-votes: u1, reject-votes: u0, submitted-at: u12345})
```

#### Check governance configuration

```clarity
(contract-call? .ScholarChain get-governance-config)
;; {accept-quorum: u3, reject-quorum: u3, reviewer-count: u2}
```

### Running the Test Suite

```bash
cd ScholarChain/ScholarChain_contract
npm test
```

Tests run against Clarinet's simnet environment using Vitest and the Clarinet JS SDK.

---

## Contract Functions Documentation

### Owner Administration

These functions are restricted to the `CONTRACT-OWNER` — the address that deployed the contract.

---

#### `add-reviewer`

```clarity
(define-public (add-reviewer (reviewer principal)) (response bool uint))
```

Adds a principal to the active reviewer registry and increments the reviewer count.

| Parameter | Type | Description |
|---|---|---|
| `reviewer` | `principal` | The address to grant reviewer status |

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-OWNER` (u100), `ERR-ALREADY-REVIEWER` (u102)

---

#### `remove-reviewer`

```clarity
(define-public (remove-reviewer (reviewer principal)) (response bool uint))
```

Removes a principal from the reviewer registry, cleans up any active delegation for that principal, and decrements the reviewer count.

| Parameter | Type | Description |
|---|---|---|
| `reviewer` | `principal` | The address to remove from the reviewer registry |

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-OWNER` (u100), `ERR-NOT-REVIEWER` (u101)

---

#### `set-accept-quorum`

```clarity
(define-public (set-accept-quorum (new-quorum uint)) (response bool uint))
```

Updates the number of accept votes required to mark a paper as accepted.

| Parameter | Type | Description |
|---|---|---|
| `new-quorum` | `uint` | New quorum value; must be >= 1 |

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-OWNER` (u100), `ERR-INVALID-QUORUM` (u106)

---

#### `set-reject-quorum`

```clarity
(define-public (set-reject-quorum (new-quorum uint)) (response bool uint))
```

Updates the number of reject votes required to mark a paper as rejected.

| Parameter | Type | Description |
|---|---|---|
| `new-quorum` | `uint` | New quorum value; must be >= 1 |

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-OWNER` (u100), `ERR-INVALID-QUORUM` (u106)

---

### Paper Submission

#### `submit-paper`

```clarity
(define-public (submit-paper
    (title (string-ascii 128))
    (content-hash (buff 32)))
  (response uint uint))
```

Submits a new research paper for review. Open to any principal — no reviewer status required. The `content-hash` must be the SHA-256 digest of the off-chain document, providing a tamper-evident link between the on-chain record and the actual paper content.

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 128` | Non-empty title of the paper (max 128 ASCII characters) |
| `content-hash` | `buff 32` | SHA-256 hash of the off-chain document (exactly 32 bytes) |

**Returns:** `(ok paper-id)` — the assigned numeric ID for the new paper.

**Errors:** `ERR-INVALID-TITLE` (u110), `ERR-INVALID-HASH` (u111)

---

### Delegation

#### `delegate-vote`

```clarity
(define-public (delegate-vote (delegate principal)) (response bool uint))
```

Delegates the caller's voting power to another active reviewer. The delegate will vote on behalf of the delegator. Calling this function again with a different address overwrites the existing delegation. The caller must be a registered reviewer; the target must also be a registered reviewer and cannot be the caller themselves.

| Parameter | Type | Description |
|---|---|---|
| `delegate` | `principal` | Address of the reviewer to receive delegated voting power |

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-REVIEWER` (u101), `ERR-SELF-DELEGATE` (u107), `ERR-DELEGATE-NOT-REVIEWER` (u108)

---

#### `revoke-delegation`

```clarity
(define-public (revoke-delegation) (response bool uint))
```

Removes the caller's active delegation, restoring direct voting rights to the caller.

**Returns:** `(ok true)` on success.

**Errors:** `ERR-NOT-REVIEWER` (u101), `ERR-NO-DELEGATION` (u109)

---

### Voting

#### `cast-vote`

```clarity
(define-public (cast-vote (paper-id uint) (accept bool)) (response uint uint))
```

Casts a vote on an open paper. The caller must be a registered reviewer. If the caller has an active delegation, the vote is recorded under the delegate's address to prevent double-counting; the caller initiates the transaction but the effective voter slot consumed is the delegate's.

Vote tallies are updated atomically. If the new tally meets or exceeds the accept quorum, the paper status is set to `STATUS-ACCEPTED` (u1). If the reject tally meets or exceeds the reject quorum, the status is set to `STATUS-REJECTED` (u2). Otherwise the paper remains `STATUS-OPEN` (u0).

| Parameter | Type | Description |
|---|---|---|
| `paper-id` | `uint` | ID of the paper to vote on |
| `accept` | `bool` | `true` to vote accept; `false` to vote reject |

**Returns:** `(ok new-status)` — the paper's status after the vote (u0, u1, or u2).

**Errors:** `ERR-NOT-REVIEWER` (u101), `ERR-PAPER-NOT-FOUND` (u103), `ERR-ALREADY-VOTED` (u104), `ERR-PAPER-CLOSED` (u105)

---

### Read-Only Functions

#### `get-paper`

```clarity
(define-read-only (get-paper (paper-id uint))
  (optional {author: principal, title: string-ascii, content-hash: buff,
             status: uint, accept-votes: uint, reject-votes: uint, submitted-at: uint}))
```

Returns the full record for a paper, or `none` if no paper exists with the given ID.

---

#### `is-reviewer`

```clarity
(define-read-only (is-reviewer (addr principal)) bool)
```

Returns `true` if `addr` is an active registered reviewer, `false` otherwise.

---

#### `get-delegation`

```clarity
(define-read-only (get-delegation (delegator principal)) (optional principal))
```

Returns the delegate address for `delegator`, or `none` if no delegation exists.

---

#### `get-vote`

```clarity
(define-read-only (get-vote (paper-id uint) (voter principal)) (optional bool))
```

Returns the vote recorded for the effective voter on a given paper (`some true` = accept, `some false` = reject), or `none` if no vote has been cast.

---

#### `get-governance-config`

```clarity
(define-read-only (get-governance-config)
  {accept-quorum: uint, reject-quorum: uint, reviewer-count: uint})
```

Returns a snapshot of the current governance configuration: the accept quorum, reject quorum, and total number of active reviewers.

---

#### `get-next-paper-id`

```clarity
(define-read-only (get-next-paper-id) uint)
```

Returns the ID that will be assigned to the next submitted paper. Useful for off-chain indexing and iteration over all submitted papers (IDs are sequential starting from u1).

---

## Deployment Guide

### Deploy to Stacks Testnet

1. Ensure Clarinet is installed and the project compiles cleanly:

   ```bash
   clarinet check
   ```

2. Configure your deployer account. Add your testnet private key to `~/.stacks-cli/accounts.json` or use the Hiro Web Wallet for browser-based deployment.

3. Deploy using the Stacks CLI:

   ```bash
   stacks deploy \
     --contract contracts/ScholarChain.clar \
     --contract-name ScholarChain \
     --network testnet \
     --fee 2000
   ```

   Alternatively, deploy through [Hiro Explorer](https://explorer.hiro.so/?chain=testnet) by uploading the contract source directly.

4. Confirm deployment on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet) by searching for your deployer address.

### Deploy to Stacks Mainnet

The same steps apply; replace `--network testnet` with `--network mainnet` and fund the deployer address with real STX for transaction fees.

```bash
stacks deploy \
  --contract contracts/ScholarChain.clar \
  --contract-name ScholarChain \
  --network mainnet \
  --fee 5000
```

### Post-Deployment Configuration

After deployment the contract owner (the deployer address) should:

1. Register initial reviewers using `add-reviewer`.
2. Adjust quorum values as appropriate for the reviewer panel size using `set-accept-quorum` and `set-reject-quorum`.
3. Communicate the contract address to authors and reviewers so they can submit papers and cast votes.

### Clarinet Integration Tests

For end-to-end testing against a local simnet before deployment:

```bash
cd ScholarChain/ScholarChain_contract
clarinet integrate   # starts a local Stacks devnet
```

Or run unit tests using the Clarinet JS SDK:

```bash
npm test
```

---

## Security Notes

### Contract Ownership

The `CONTRACT-OWNER` is set to `tx-sender` at the time of contract deployment and is immutable. This means ownership cannot be transferred. If the deployer's private key is lost or compromised, there is no way to recover administrative control. Operators should secure the deployer key with the same diligence as a multisig wallet.

### Quorum and Reviewer Management

- Lowering the quorum after papers have accumulated votes can inadvertently cause open papers to remain unaffected — quorum checks apply only at vote-cast time. New votes on those papers will use the updated quorum.
- Removing a reviewer does not invalidate their previously cast votes. Votes already recorded under a removed reviewer's effective address remain counted in a paper's tally.
- Removing a reviewer cleans up their outbound delegation, but does not remove delegations *pointing to* that reviewer from other principals. Reviewers delegating to a subsequently removed reviewer will still be recorded as delegating to them, though the delegation will point to a non-active address. These delegators should revoke and re-delegate.

### Delegation Double-Vote Prevention

When a reviewer with an active delegation calls `cast-vote`, the vote is recorded under the *delegate's* effective voter slot, not the delegator's. This prevents the delegate from voting separately on the same paper. The scheme does not, however, prevent a delegator from revoking their delegation and then voting directly if the delegate has not yet voted; operators should be aware of this window.

### On-Chain Data and Content Integrity

The contract stores a 32-byte SHA-256 `content-hash` for each paper rather than the full document. The actual paper must be stored off-chain (e.g., IPFS, Arweave, or a traditional repository). Anyone can verify that an off-chain document matches the on-chain record by computing its SHA-256 digest and comparing it to the stored hash. ScholarChain makes no guarantees about the availability or authenticity of off-chain content.

### Replay and Front-Running

Clarity contracts on Stacks are protected from cross-chain replay by the Bitcoin anchor. However, vote transactions are public in the mempool and could be observed before inclusion. In a competitive governance scenario, front-running is possible. Future versions could incorporate commit-reveal voting to mitigate this.

### Audit Recommendation

This contract has not been formally audited. Before deploying to mainnet for production use, a thorough third-party security audit is strongly recommended.
