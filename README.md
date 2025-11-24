# ArtVault

An escrow smart contract optimized for digital art and NFT marketplace transactions on the Stacks blockchain. ArtVault ensures secure, simultaneous transfer of tokenized assets and payments through a trustless escrow mechanism.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Escrow Lifecycle](#escrow-lifecycle)
- [Deployment](#deployment)
- [Security Notes](#security-notes)
- [Error Codes](#error-codes)
- [License](#license)

## Overview

ArtVault provides a decentralized escrow service designed specifically for NFT and digital art transactions. It eliminates counterparty risk by holding buyer funds in escrow until the seller confirms the NFT transfer, with built-in dispute resolution, expiration handling, and platform fee management.

## Features

- **Trustless Escrow**: Secure holding of STX payments until transaction completion
- **Expiration Protection**: Built-in expiry mechanism to protect buyer funds
- **Dispute Resolution**: Contract owner arbitration for disputed transactions
- **Platform Fee System**: Configurable fee structure (default 2.5%)
- **User Escrow Tracking**: Track all escrows per user (up to 100 per address)
- **Multiple Status States**: Comprehensive transaction state management
- **Automatic Refunds**: Buyers can claim refunds for expired escrows

## Technical Specifications

| Specification | Value |
|--------------|-------|
| Blockchain | Stacks |
| Language | Clarity 3 |
| Default Platform Fee | 2.5% (25 basis points / 10) |
| Maximum Platform Fee | 10% |
| Max Escrows Per User | 100 |
| Epoch | Latest |

### Escrow Status Codes

| Status | Code | Description |
|--------|------|-------------|
| PENDING | 0 | Escrow created, awaiting funding |
| FUNDED | 1 | Buyer has deposited funds |
| COMPLETED | 2 | Transaction successfully completed |
| CANCELLED | 3 | Escrow cancelled before funding |
| DISPUTED | 4 | Transaction under dispute |
| REFUNDED | 5 | Funds returned to buyer |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (for mainnet deployment)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/ArtVault.git
cd ArtVault
```

2. Install dependencies and verify the contract:
```bash
cd ArtVault_contract
clarinet check
```

3. Run tests:
```bash
clarinet test
```

4. Launch local development console:
```bash
clarinet console
```

## Usage

### Creating an Escrow (Buyer)

A buyer initiates an escrow by specifying the seller, NFT contract, token ID, price, and expiration period:

```clarity
(contract-call? .ArtVault create-escrow
  'ST1SELLER...          ;; seller principal
  'ST1NFTCONTRACT...     ;; NFT contract address
  u1                     ;; token ID
  u1000000               ;; price in microSTX (1 STX)
  u144                   ;; expiry in blocks (~24 hours)
)
```

### Funding an Escrow (Buyer)

After creating the escrow, the buyer must fund it with the agreed price:

```clarity
(contract-call? .ArtVault fund-escrow u0)  ;; escrow-id
```

### Completing a Transaction (Seller)

Once the seller has transferred the NFT to the buyer, they complete the escrow to release funds:

```clarity
(contract-call? .ArtVault complete-escrow u0)  ;; escrow-id
```

### Cancelling an Escrow (Buyer)

Buyers can cancel unfunded escrows:

```clarity
(contract-call? .ArtVault cancel-escrow u0)  ;; escrow-id
```

### Requesting a Refund (Buyer)

If the escrow expires without completion, buyers can claim their refund:

```clarity
(contract-call? .ArtVault request-refund u0)  ;; escrow-id
```

### Disputing a Transaction

Either party can dispute a funded escrow:

```clarity
(contract-call? .ArtVault dispute-escrow u0)  ;; escrow-id
```

### Querying Escrow Information

```clarity
;; Get escrow details
(contract-call? .ArtVault get-escrow u0)

;; Get escrow status
(contract-call? .ArtVault get-escrow-status u0)

;; Get user's escrows
(contract-call? .ArtVault get-user-escrows 'ST1USER...)

;; Check if expired
(contract-call? .ArtVault is-escrow-expired u0)

;; Get contract balance
(contract-call? .ArtVault get-contract-balance)
```

## Contract Functions

### Public Functions

#### `create-escrow`
Creates a new escrow for an NFT sale.

**Parameters:**
- `seller` (principal): Seller's address
- `nft-contract` (principal): NFT contract address
- `token-id` (uint): Token identifier
- `price` (uint): Price in microSTX
- `expiry-blocks` (uint): Number of blocks until expiration

**Returns:** `(ok uint)` - The new escrow ID

#### `fund-escrow`
Deposits STX to fund an existing escrow.

**Parameters:**
- `escrow-id` (uint): Escrow identifier

**Returns:** `(ok true)` on success

#### `complete-escrow`
Completes the escrow and releases funds to seller (minus platform fee).

**Parameters:**
- `escrow-id` (uint): Escrow identifier

**Returns:** `(ok true)` on success

#### `cancel-escrow`
Cancels an unfunded escrow.

**Parameters:**
- `escrow-id` (uint): Escrow identifier

**Returns:** `(ok true)` on success

#### `request-refund`
Claims refund for an expired, funded escrow.

**Parameters:**
- `escrow-id` (uint): Escrow identifier

**Returns:** `(ok true)` on success

#### `dispute-escrow`
Initiates a dispute for a funded escrow.

**Parameters:**
- `escrow-id` (uint): Escrow identifier

**Returns:** `(ok true)` on success

#### `resolve-dispute`
Resolves a dispute (contract owner only).

**Parameters:**
- `escrow-id` (uint): Escrow identifier
- `refund-buyer` (bool): True to refund buyer, false to pay seller

**Returns:** `(ok true)` on success

#### `set-platform-fee`
Updates the platform fee percentage (contract owner only).

**Parameters:**
- `new-fee` (uint): New fee in basis points divided by 10 (max 100 = 10%)

**Returns:** `(ok true)` on success

### Read-Only Functions

| Function | Parameters | Returns | Description |
|----------|------------|---------|-------------|
| `get-escrow` | `escrow-id` | `(optional {...})` | Full escrow details |
| `get-escrow-status` | `escrow-id` | `(ok uint)` | Current status code |
| `get-user-escrows` | `user` | `(list uint)` | List of user's escrow IDs |
| `get-escrow-count` | none | `uint` | Total escrows created |
| `get-platform-fee` | none | `uint` | Current platform fee |
| `is-escrow-expired` | `escrow-id` | `(ok bool)` | Expiration status |
| `get-contract-balance` | none | `uint` | Contract STX balance |

## Escrow Lifecycle

```
[Buyer Creates Escrow] --> PENDING
        |
        v
[Buyer Funds Escrow] --> FUNDED
        |
    +---+---+---+
    |       |   |
    v       v   v
COMPLETED  DISPUTED  [Expired]
(Seller)   (Either)     |
              |         v
              v      REFUNDED
         [Owner      (Buyer)
         Resolves]
              |
        +-----+-----+
        |           |
        v           v
    REFUNDED   COMPLETED

[PENDING] --> CANCELLED (Buyer cancels before funding)
```

## Deployment

### Testnet Deployment

1. Configure your Clarinet.toml with testnet settings

2. Deploy using Clarinet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Ensure your wallet has sufficient STX for deployment fees

2. Generate deployment plan:
```bash
clarinet deployments generate --mainnet
```

3. Review the deployment plan carefully

4. Apply deployment:
```bash
clarinet deployments apply --mainnet
```

### Post-Deployment

1. Verify the contract on the Stacks Explorer
2. Test all functions with small amounts first
3. Set appropriate platform fee if different from default
4. Document the deployed contract address

## Security Notes

### Access Control

- **Contract Owner**: Set at deployment as the deploying address. Has exclusive rights to:
  - Resolve disputes
  - Modify platform fees
  - Receive platform fee revenue

- **Buyers**: Can create, fund, cancel (if pending), request refunds (if expired), and dispute escrows

- **Sellers**: Can complete escrows and initiate disputes

### Important Considerations

1. **NFT Transfer Verification**: This contract does NOT automatically verify NFT transfers. The seller must manually transfer the NFT before completing the escrow. Buyers should verify NFT receipt before the seller completes.

2. **Expiration Management**: Set appropriate expiry periods. Too short may not allow transaction completion; too long locks funds unnecessarily.

3. **Dispute Resolution**: Disputes require manual intervention by the contract owner. Implement off-chain communication channels for dispute evidence.

4. **Fee Calculation**: Platform fees are calculated as `(price * fee_percent) / 1000`. Ensure prices are sufficient to cover meaningful fees.

5. **Escrow Limits**: Each user can have up to 100 escrows tracked. Plan accordingly for high-volume users.

6. **Block Time Variability**: Stacks block times can vary. Account for this when setting expiration periods.

### Best Practices

- Always verify counterparty addresses before creating escrows
- Use reasonable expiration periods (144 blocks ~ 24 hours)
- For high-value transactions, consider shorter expiration windows
- Keep records of all escrow IDs for your transactions
- Verify NFT transfer before completing escrow (sellers)
- Verify NFT receipt before seller completes (buyers)

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller not authorized for this action |
| u101 | ERR-ESCROW-NOT-FOUND | Escrow ID does not exist |
| u102 | ERR-ESCROW-ALREADY-EXISTS | Escrow already exists (unused) |
| u103 | ERR-INVALID-STATUS | Operation not valid for current status |
| u104 | ERR-INVALID-AMOUNT | Invalid price or fee amount |
| u105 | ERR-TRANSFER-FAILED | STX transfer failed |
| u106 | ERR-CANNOT-CANCEL | Cannot cancel in current state |
| u107 | ERR-ESCROW-EXPIRED | Escrow has expired |
| u108 | ERR-NOT-EXPIRED | Escrow has not yet expired |
| u109 | ERR-INVALID-EXPIRY | Invalid expiration value |

## License

This project is licensed under the MIT License - see the LICENSE file for details.

---

## Contributing

Contributions are welcome! Please read our contributing guidelines and submit pull requests for any enhancements.

## Support

For questions, issues, or feature requests, please open an issue on the GitHub repository.
