# FinanceLink

An escrow protocol for trade financing built on the Stacks blockchain. FinanceLink secures loan principal and interest in tokenized form until the underlying trade obligation is fulfilled, providing a trustless mechanism for trade finance transactions.

## Overview

FinanceLink enables secure trade financing through smart contract-based escrow. Borrowers deposit funds (principal + interest) into escrow, which are held until trade obligations are confirmed by authorized arbiters or lenders. Upon confirmation, funds are released to lenders, ensuring all parties fulfill their obligations before fund transfer.

## Features

- **Escrow Management**: Create and manage escrow agreements between borrowers and lenders
- **Tokenized Positions**: SIP-010 compliant fungible tokens represent escrow deposits
- **Trade Confirmation**: Arbiter-based verification system for trade fulfillment
- **Deadline Enforcement**: Time-bound escrows with automatic expiration
- **Refund Mechanism**: Borrowers can reclaim funds if trade obligations are not met by deadline
- **Platform Fees**: Configurable fee structure (default 1%, max 10%)
- **Multi-party Authorization**: Lenders and approved arbiters can confirm trade fulfillment
- **Transparent State Tracking**: Complete escrow lifecycle management (Created, Funded, Completed, Cancelled)
- **Event Logging**: Comprehensive event emission for off-chain tracking

## Technical Specifications

### Blockchain
- **Network**: Stacks
- **Language**: Clarity v3
- **Token Standard**: SIP-010 (Fungible Token)

### Contract Details
- **Name**: FinanceLink
- **Version**: 1.0.0
- **Clarity Version**: 3
- **Epoch**: Latest

### Data Structures

**Escrow Structure**
- Borrower and lender principals
- Principal amount and interest amount
- Deadline (block height)
- Status tracking (Created, Funded, Completed, Cancelled)
- Trade fulfillment confirmation
- Timestamp records (created, funded, completed)

**Status Constants**
- `status-created` (u1): Escrow initialized
- `status-funded` (u2): Borrower has deposited funds
- `status-completed` (u3): Funds released to lender
- `status-cancelled` (u4): Escrow cancelled and refunded

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Only contract owner can perform this action |
| u101 | err-not-found | Escrow not found |
| u102 | err-unauthorized | Caller not authorized |
| u103 | err-already-exists | Resource already exists |
| u104 | err-invalid-amount | Invalid amount specified |
| u105 | err-insufficient-funds | Insufficient funds for operation |
| u106 | err-escrow-locked | Escrow is locked (before deadline) |
| u107 | err-escrow-expired | Escrow deadline has passed |
| u108 | err-escrow-not-funded | Escrow has not been funded |
| u109 | err-invalid-status | Invalid escrow status for operation |
| u110 | err-trade-not-fulfilled | Trade obligation not confirmed |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- [Node.js](https://nodejs.org/) v18 or higher
- [npm](https://www.npmjs.com/) or [yarn](https://yarnpkg.com/)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd FinanceLink
```

2. Install dependencies:
```bash
cd FinanceLink_contract
npm install
```

3. Run tests:
```bash
npm test
```

4. Run tests with coverage:
```bash
npm run test:report
```

5. Watch mode for development:
```bash
npm run test:watch
```

## Usage Examples

### Creating an Escrow

```clarity
;; Borrower creates an escrow agreement
;; Parameters: lender address, principal amount, interest amount, deadline (block height)
(contract-call? .FinanceLink create-escrow
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
    u1000000  ;; 1 STX principal (in microSTX)
    u100000   ;; 0.1 STX interest
    u1000)    ;; Deadline at block 1000

;; Returns: (ok u1) - escrow ID
```

### Funding an Escrow

```clarity
;; Borrower funds the escrow with total amount (principal + interest)
(contract-call? .FinanceLink fund-escrow
    u1         ;; escrow-id
    u1100000)  ;; total amount (principal + interest)

;; Transfers STX to contract and mints escrow tokens to borrower
;; Returns: (ok true)
```

### Confirming Trade Fulfillment

```clarity
;; Lender or arbiter confirms trade obligation is fulfilled
(contract-call? .FinanceLink confirm-trade-fulfillment
    u1                                    ;; escrow-id
    "Trade goods received and verified")  ;; confirmation notes

;; Returns: (ok true)
```

### Releasing Funds

```clarity
;; After trade confirmation, release funds to lender
(contract-call? .FinanceLink release-funds u1)

;; Transfers funds to lender (minus platform fee)
;; Burns escrow tokens from borrower
;; Returns: (ok true)
```

### Cancelling an Escrow

```clarity
;; Borrower cancels escrow after deadline if trade not fulfilled
(contract-call? .FinanceLink cancel-escrow u1)

;; Can only be called after deadline has passed
;; Refunds full amount to borrower
;; Returns: (ok true)
```

### Administrative Functions

```clarity
;; Add an arbiter (contract owner only)
(contract-call? .FinanceLink set-arbiter
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
    true)

;; Update platform fee (contract owner only)
;; Fee is in basis points (100 = 1%)
(contract-call? .FinanceLink set-platform-fee u200)  ;; 2% fee
```

## Contract Functions Documentation

### Public Functions

#### create-escrow
```clarity
(define-public (create-escrow (lender principal) (principal-amount uint) (interest-amount uint) (deadline uint)))
```
Initializes a new escrow agreement between borrower (tx-sender) and lender.

**Parameters:**
- `lender`: Principal address of the lender
- `principal-amount`: Loan principal in microSTX
- `interest-amount`: Interest amount in microSTX
- `deadline`: Block height deadline for trade fulfillment

**Returns:** `(ok escrow-id)` on success

**Requirements:**
- Principal amount must be greater than 0
- Interest amount must be >= 0
- Deadline must be in the future
- Borrower and lender must be different addresses

---

#### fund-escrow
```clarity
(define-public (fund-escrow (escrow-id uint) (amount uint)))
```
Borrower deposits funds into the escrow.

**Parameters:**
- `escrow-id`: ID of the escrow to fund
- `amount`: Total amount to deposit (must equal principal + interest)

**Returns:** `(ok true)` on success

**Requirements:**
- Caller must be the borrower
- Escrow status must be "created"
- Amount must match total escrow amount
- Current block height must be before deadline
- Caller must have sufficient STX balance

**Effects:**
- Transfers STX from borrower to contract
- Mints escrow tokens to borrower
- Updates escrow status to "funded"

---

#### confirm-trade-fulfillment
```clarity
(define-public (confirm-trade-fulfillment (escrow-id uint) (notes (string-ascii 256))))
```
Confirms that the underlying trade obligation has been fulfilled.

**Parameters:**
- `escrow-id`: ID of the escrow
- `notes`: Confirmation notes (max 256 ASCII characters)

**Returns:** `(ok true)` on success

**Requirements:**
- Caller must be either the lender or an approved arbiter
- Escrow status must be "funded"

**Effects:**
- Records confirmation details
- Marks trade as fulfilled

---

#### release-funds
```clarity
(define-public (release-funds (escrow-id uint)))
```
Releases escrowed funds to the lender after trade fulfillment.

**Parameters:**
- `escrow-id`: ID of the escrow

**Returns:** `(ok true)` on success

**Requirements:**
- Escrow status must be "funded"
- Trade must be confirmed as fulfilled
- Caller must be either lender or borrower

**Effects:**
- Burns escrow tokens from borrower
- Transfers funds to lender (minus platform fee)
- Transfers platform fee to contract owner
- Updates escrow status to "completed"

---

#### cancel-escrow
```clarity
(define-public (cancel-escrow (escrow-id uint)))
```
Cancels escrow and refunds borrower if trade not fulfilled by deadline.

**Parameters:**
- `escrow-id`: ID of the escrow

**Returns:** `(ok true)` on success

**Requirements:**
- Caller must be the borrower
- Escrow status must be "funded"
- Trade must NOT be fulfilled
- Current block height must be after deadline

**Effects:**
- Burns escrow tokens from borrower
- Refunds full amount to borrower
- Updates escrow status to "cancelled"

---

#### set-arbiter
```clarity
(define-public (set-arbiter (arbiter principal) (approved bool)))
```
Adds or removes an arbiter (contract owner only).

**Parameters:**
- `arbiter`: Principal address to authorize/deauthorize
- `approved`: true to authorize, false to revoke

**Returns:** `(ok true)` on success

**Requirements:**
- Caller must be contract owner

---

#### set-platform-fee
```clarity
(define-public (set-platform-fee (new-fee uint)))
```
Updates the platform fee percentage (contract owner only).

**Parameters:**
- `new-fee`: Fee in basis points (100 = 1%)

**Returns:** `(ok true)` on success

**Requirements:**
- Caller must be contract owner
- Fee must be <= 1000 (10%)

---

### Read-Only Functions

#### get-escrow
```clarity
(define-read-only (get-escrow (escrow-id uint)))
```
Returns complete escrow details.

**Returns:** `(optional escrow-data)`

---

#### get-escrow-balance
```clarity
(define-read-only (get-escrow-balance (escrow-id uint)))
```
Returns current balance held in escrow.

**Returns:** `(optional uint)`

---

#### get-user-escrows
```clarity
(define-read-only (get-user-escrows (user principal)))
```
Returns list of escrow IDs associated with a user.

**Returns:** `(list 100 uint)`

---

#### get-trade-confirmation
```clarity
(define-read-only (get-trade-confirmation (escrow-id uint)))
```
Returns trade confirmation details including arbiter and notes.

**Returns:** `(optional confirmation-data)`

---

#### is-arbiter
```clarity
(define-read-only (is-arbiter (address principal)))
```
Checks if an address is an authorized arbiter.

**Returns:** `bool`

---

#### get-platform-fee
```clarity
(define-read-only (get-platform-fee))
```
Returns current platform fee percentage.

**Returns:** `uint` (basis points)

---

#### get-escrow-count
```clarity
(define-read-only (get-escrow-count))
```
Returns total number of escrows created.

**Returns:** `uint`

---

#### get-escrow-token-balance
```clarity
(define-read-only (get-escrow-token-balance (owner principal)))
```
Returns escrow token balance for an address.

**Returns:** `uint`

---

#### calculate-total-amount
```clarity
(define-read-only (calculate-total-amount (principal-amount uint) (interest-amount uint)))
```
Helper function to calculate total escrow amount.

**Returns:** `(ok uint)`

---

#### is-escrow-active
```clarity
(define-read-only (is-escrow-active (escrow-id uint)))
```
Checks if an escrow is currently active (funded and not expired).

**Returns:** `(ok bool)` or `(err error-code)`

---

## Deployment Guide

### Local Development

1. Start Clarinet console:
```bash
cd FinanceLink_contract
clarinet console
```

2. Deploy contract:
```clarity
::deploy_contract
```

3. Test contract functions interactively in the console.

### Testnet Deployment

1. Configure your testnet account in `Clarinet.toml`:
```toml
[accounts.deployer]
mnemonic = "your mnemonic phrase here"
```

2. Deploy to testnet:
```bash
clarinet deployment generate --testnet
clarinet deployment apply --testnet
```

### Mainnet Deployment

1. Review and audit the contract thoroughly
2. Configure mainnet account
3. Generate deployment plan:
```bash
clarinet deployment generate --mainnet
```

4. Review the deployment plan carefully
5. Deploy to mainnet:
```bash
clarinet deployment apply --mainnet
```

### Post-Deployment Configuration

After deployment, the contract owner should:

1. Set initial arbiters:
```clarity
(contract-call? .FinanceLink set-arbiter '<arbiter-address> true)
```

2. Configure platform fee if different from default (1%):
```clarity
(contract-call? .FinanceLink set-platform-fee u200)  ;; 2%
```

## Security Notes

### Auditing
This contract has not been professionally audited. It is strongly recommended to:
- Conduct a professional security audit before mainnet deployment
- Perform extensive testing on testnet
- Start with small transaction amounts

### Security Features

1. **Access Control**: Role-based permissions for borrowers, lenders, and arbiters
2. **State Machine**: Strict status transitions prevent unauthorized state changes
3. **Time Locks**: Deadline enforcement prevents premature or late actions
4. **Amount Validation**: All amounts are validated before state changes
5. **Atomic Operations**: Fund transfers and state updates occur atomically
6. **Token Backing**: Escrow tokens represent actual deposited funds

### Known Considerations

1. **Arbiter Trust**: The system relies on honest arbiters for trade confirmation
2. **Deadline Management**: Block height-based deadlines may vary in real time
3. **Platform Fee**: Fee is deducted during fund release, not at deposit
4. **Token Transfers**: Escrow tokens should not be transferred; they represent locked positions
5. **Gas Costs**: Complex operations may require significant transaction fees
6. **User Limits**: Maximum 100 escrows per user address

### Best Practices

1. **Borrowers**:
   - Only fund escrow after confirming trade agreement details
   - Ensure sufficient funds before calling fund-escrow
   - Monitor deadline and trade confirmation status
   - Cancel promptly after deadline if trade not fulfilled

2. **Lenders**:
   - Verify escrow details before accepting trade
   - Confirm trade fulfillment promptly to enable fund release
   - Monitor escrow status through blockchain events

3. **Arbiters**:
   - Thoroughly verify trade obligations before confirmation
   - Provide detailed notes in confirmation
   - Act impartially and consistently

4. **Contract Owner**:
   - Carefully vet arbiters before authorization
   - Keep platform fees reasonable to encourage usage
   - Monitor contract activity for anomalies

### Emergency Procedures

If issues arise:
1. Contract owner cannot pause or modify existing escrows
2. Users must rely on built-in cancellation mechanisms
3. Funds can only be released through designated functions
4. No admin functions can override escrow state transitions

## Development

### Project Structure

```
FinanceLink/
├── FinanceLink_contract/
│   ├── contracts/
│   │   └── FinanceLink.clar       # Main contract
│   ├── tests/                      # Test files
│   ├── settings/                   # Clarinet settings
│   ├── Clarinet.toml              # Clarinet configuration
│   ├── package.json               # Node dependencies
│   ├── tsconfig.json              # TypeScript config
│   └── vitest.config.js           # Test configuration
└── README.md                       # This file
```

### Running Tests

```bash
cd FinanceLink_contract

# Run all tests
npm test

# Run tests with coverage report
npm run test:report

# Watch mode for development
npm run test:watch
```

### Contributing

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## License

ISC

## Support

For questions, issues, or contributions, please open an issue on the project repository.

## Disclaimer

This software is provided "as is" without warranty of any kind. Use at your own risk. Always conduct thorough testing and security audits before deploying to mainnet or handling real funds.
