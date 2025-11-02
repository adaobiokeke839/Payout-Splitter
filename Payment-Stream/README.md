# Multi-Party Revenue Distribution Protocol Contract

A sophisticated Clarity smart contract system for automated proportional revenue distribution among multiple stakeholders on the Stacks blockchain.

## Overview

This protocol enables creation of configurable payment splits with percentage-based allocations, supports multiple concurrent distributions, and provides comprehensive tracking of all revenue flows. It is ideal for collaborative projects, partnerships, royalty payments, and any scenario requiring transparent, automated fund distribution among predefined recipients.

## Features

- **Flexible Revenue Splits**: Create multiple independent payment distribution schemes
- **Percentage-Based Allocation**: Define precise share allocations using basis points (0.01% precision)
- **Multi-Stakeholder Support**: Distribute funds among up to 20 recipients per split
- **Comprehensive Audit Trail**: Track all payments and distributions with historical records
- **Access Control**: Owner-based permissions with emergency pause functionality
- **Index Optimization**: Efficient lookup of user-associated splits
- **Balance Threshold Protection**: Minimum distribution amounts to prevent dust attacks

## Technical Specifications

### Constants

- **Maximum Percentage Points**: 10,000 (representing 100.00%)
- **Minimum Distribution Threshold**: 1,000,000 micro-STX
- **Maximum Recipients Per Split**: 20
- **Maximum Split Name Length**: 50 ASCII characters
- **Maximum Splits Per User Index**: 100

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u1001 | ERR-UNAUTHORIZED-ACCESS | Caller lacks required permissions |
| u1002 | ERR-INVALID-RECIPIENT | Recipient address is invalid |
| u1003 | ERR-INVALID-PERCENTAGE | Percentage value out of bounds |
| u1004 | ERR-INSUFFICIENT-BALANCE | Contract balance too low |
| u1005 | ERR-ALREADY-EXISTS | Resource already exists |
| u1006 | ERR-NOT-FOUND | Requested resource not found |
| u1007 | ERR-INVALID-AMOUNT | Amount value invalid |
| u1008 | ERR-PERCENTAGE-OVERFLOW | Total percentages exceed 100% |
| u1009 | ERR-EMPTY-RECIPIENTS-LIST | No recipients provided |
| u1010 | ERR-PAYMENT-FAILED | Transfer operation failed |
| u1011 | ERR-INVALID-TOKEN-CONTRACT | Token contract invalid |
| u1012 | ERR-INVALID-NAME | Split name validation failed |
| u1013 | ERR-INVALID-RECIPIENTS | Recipients list validation failed |

## Core Functions

### Public Functions

#### establish-payment-split

Creates a new revenue split with specified recipients and allocations.

**Parameters:**
- `split-name` (string-ascii 50): Name identifier for the split
- `recipient-data-list` (list 20): List of recipient objects with percentage allocations

**Returns:** `(response uint uint)` - Split ID on success

**Example:**
```clarity
(establish-payment-split 
  "Project Revenue Split"
  (list
    { recipient: 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7, percentage: u5000 }
    { recipient: 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE, percentage: u3000 }
    { recipient: 'SPAXYA5XS51713FDTQ8H94EJ4V579CXMTRNBZKSF, percentage: u2000 }
  )
)
```

#### execute-revenue-distribution

Distributes accumulated contract balance to split stakeholders based on their allocations.

**Parameters:**
- `split-id` (uint): ID of the payment split
- `recipient-list` (list 20 principal): List of recipient addresses

**Returns:** `(response { split-id: uint, amount: uint } uint)`

**Requirements:**
- Protocol must not be paused
- Split must be active
- Contract balance must meet minimum threshold
- Caller must be split owner or contract owner

#### contribute-to-split

Deposits funds into the contract for future distribution to a specific split.

**Parameters:**
- `split-id` (uint): Target split ID
- `deposit-amount` (uint): Amount in micro-STX

**Returns:** `(response bool uint)`

#### adjust-stakeholder-share

Updates a stakeholder's allocation percentage within a split.

**Parameters:**
- `split-id` (uint): Target split ID
- `recipient-address` (principal): Stakeholder address
- `updated-percentage` (uint): New percentage allocation

**Returns:** `(response bool uint)`

**Requirements:**
- Caller must be split owner
- Split must be active
- New percentage must be valid (1-10000)

#### deactivate-payment-split

Deactivates a payment split, preventing further distributions.

**Parameters:**
- `split-id` (uint): Split to deactivate

**Returns:** `(response bool uint)`

#### pause-protocol

Emergency pause mechanism to halt all protocol operations.

**Returns:** `(response bool uint)`

**Requirements:**
- Caller must be contract owner

#### resume-protocol

Resumes normal protocol operations after pause.

**Returns:** `(response bool uint)`

**Requirements:**
- Caller must be contract owner

#### emergency-withdraw

Emergency withdrawal function for protocol owner to extract funds.

**Parameters:**
- `withdrawal-amount` (uint): Amount to withdraw

**Returns:** `(response bool uint)`

**Requirements:**
- Caller must be contract owner
- Protocol must be paused

### Read-Only Functions

#### fetch-split-details

Retrieves complete configuration for a specific split.

**Parameters:**
- `split-id` (uint): Split identifier

**Returns:** `(optional { owner: principal, name: string-ascii, total-percentage: uint, active: bool, created-at: uint })`

#### fetch-stakeholder-share

Retrieves allocation information for a specific stakeholder in a split.

**Parameters:**
- `split-id` (uint): Split identifier
- `recipient-address` (principal): Stakeholder address

**Returns:** `(optional { percentage: uint, total-received: uint, active: bool })`

#### fetch-user-splits

Retrieves all splits associated with a user (as owner or recipient).

**Parameters:**
- `user-address` (principal): User's address

**Returns:** `{ split-ids: (list 100 uint) }`

#### calculate-share-amount

Calculates proportional distribution amount for a given percentage.

**Parameters:**
- `total-amount` (uint): Total amount to distribute
- `allocation-percentage` (uint): Percentage in basis points

**Returns:** `uint` - Calculated share amount

#### validate-recipients-data

Validates complete recipient data structure including all constraints.

**Parameters:**
- `recipient-data-list` (list 20): List of recipient data

**Returns:** `bool` - Validation result

#### check-protocol-status

Returns current protocol pause status.

**Returns:** `bool` - True if paused

#### peek-next-split-id

Returns the identifier that will be assigned to the next created split.

**Returns:** `uint` - Next split ID

## Data Structures

### Payment Split Registry

Stores core split configuration:
- Owner address
- Split name
- Total percentage allocated
- Active status
- Creation block height

### Stakeholder Shares

Tracks individual allocations:
- Percentage share (basis points)
- Total amount received historically
- Active status

### User Split Index

Reverse mapping for efficient queries:
- Maps user addresses to their associated split IDs

## Security Features

### Access Control

- Split ownership verification for management operations
- Contract owner privileges for administrative functions
- Emergency pause mechanism with owner-only controls

### Validation

- Recipient address validation (prevents burn address, contract address)
- Percentage bounds checking (1-10000 basis points)
- Duplicate recipient detection
- Name format validation

### Safety Mechanisms

- Minimum distribution threshold to prevent dust attacks
- Total percentage overflow protection
- Emergency withdrawal only when paused
- Comprehensive error handling

## Usage Examples

### Creating a Revenue Split

```clarity
;; Create a 50/30/20 split for a three-party project
(contract-call? .revenue-distribution establish-payment-split
  "Alpha Project Revenue"
  (list
    { recipient: 'SP2..., percentage: u5000 }  ;; 50%
    { recipient: 'SP3..., percentage: u3000 }  ;; 30%
    { recipient: 'SP4..., percentage: u2000 }  ;; 20%
  )
)
```

### Contributing Funds

```clarity
;; Add 10 STX to split #1
(contract-call? .revenue-distribution contribute-to-split u1 u10000000)
```

### Distributing Revenue

```clarity
;; Distribute accumulated balance to all recipients
(contract-call? .revenue-distribution execute-revenue-distribution 
  u1 
  (list 'SP2... 'SP3... 'SP4...)
)
```

### Adjusting Allocations

```clarity
;; Change a stakeholder's share to 40%
(contract-call? .revenue-distribution adjust-stakeholder-share
  u1
  'SP2...
  u4000
)
```

## Best Practices

### For Split Creators

1. Verify total percentages sum to exactly 10000 (100%) for complete distribution
2. Use descriptive names for easy identification
3. Double-check recipient addresses before creation
4. Regularly review and adjust allocations as partnerships evolve

### For Contributors

1. Always verify split ID before contributing
2. Check split active status using fetch-split-details
3. Ensure split configuration matches expectations

### For Distributors

1. Provide complete recipient list to execute-revenue-distribution
2. Verify contract balance meets minimum threshold
3. Monitor distribution events for audit purposes
4. Coordinate distribution timing with stakeholders

## Integration Guide

### Querying Split Information

```clarity
;; Get split configuration
(contract-call? .revenue-distribution fetch-split-details u1)

;; Get stakeholder share
(contract-call? .revenue-distribution fetch-stakeholder-share u1 'SP2...)

;; Get all splits for a user
(contract-call? .revenue-distribution fetch-user-splits 'SP2...)
```

### Calculating Expected Payments

```clarity
;; Calculate share from total amount
(contract-call? .revenue-distribution calculate-share-amount u10000000 u2500)
;; Returns: u2500000 (25% of 10 STX)
```

## Limitations

- Maximum 20 recipients per split
- Maximum 100 splits indexed per user
- Minimum distribution threshold of 1,000,000 micro-STX (1 STX)
- Name length limited to 50 ASCII characters
- No built-in support for time-based vesting or cliffs

## Development and Testing

### Prerequisites

- Clarity CLI tools
- Stacks blockchain testnet access
- Basic understanding of Clarity programming language

### Deployment

Deploy the contract to Stacks blockchain using Clarinet or your preferred deployment tool:

```bash
clarinet deploy --testnet
```