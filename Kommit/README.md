# Kommit Smart Contract

A Clarity smart contract for the Stacks blockchain that enables users to stake STX tokens and receive Forge Tokens (SFT) in return. Users create time-locked commitment bonds that mature after a specified period, at which point they can redeem their original STX by burning the Forge Tokens.

## Overview

Kommit implements a staking mechanism where users "forge" their STX into commitment bonds. Each bond is time-locked and mints an equivalent amount of Forge Tokens to the staker. Once the forging period completes, users can redeem their bonds by burning the Forge Tokens to retrieve their original STX.

## Features

- **Time-Locked Staking**: Create commitment bonds with customizable lock periods
- **Forge Token System**: Receive fungible SFT tokens representing your staked STX
- **Bond Management**: Track multiple bonds per user with unique identifiers
- **Maturity Checking**: Verify bond maturity status before redemption
- **Master Forger Controls**: Administrative override capabilities for emergency scenarios
- **Minimum Lock Period**: Enforced minimum forging duration of approximately 1 day (144 blocks)

## Constants

| Constant | Value | Description |
|----------|-------|-------------|
| `MASTER_FORGER` | `tx-sender` | The contract deployer with administrative privileges |
| `MIN_FORGE_PERIOD` | `144` | Minimum lock period in blocks (~1 day) |
| `ERR_ACCESS_DENIED` | `u400` | Access denied error code |
| `ERR_FUNDS_INSUFFICIENT` | `u401` | Insufficient funds error code |
| `ERR_BOND_NOT_FOUND` | `u402` | Bond not found error code |
| `ERR_BOND_LOCKED` | `u403` | Bond still locked error code |
| `ERR_AMOUNT_INVALID` | `u404` | Invalid amount error code |
| `ERR_PERIOD_TOO_SHORT` | `u405` | Lock period too short error code |
| `ERR_BOND_REDEEMED` | `u406` | Bond already redeemed error code |

## Token Details

- **Name**: StakeForge Token
- **Symbol**: SFT
- **Decimals**: 6
- **Type**: Fungible Token (SIP-010 compatible)

## Data Structures

### Commitment Bonds
```clarity
{
  staked-value: uint,      // Amount of STX staked
  forged-at: uint,         // Block height when bond was created
  matures-at: uint,        // Block height when bond can be redeemed
  is-redeemed: bool        // Whether the bond has been redeemed
}
```

### Staker Bonds
```clarity
{
  bond-list: (list 100 uint)  // List of bond IDs for a staker (max 100)
}
```

## Public Functions

### `forge-commitment`
Creates a new commitment bond by staking STX.

**Parameters:**
- `stake-amount` (uint): Amount of STX to stake
- `forge-duration` (uint): Lock period in blocks

**Returns:** `{ bond-id: uint, matures-at: uint }`

**Validations:**
- Amount must be greater than 0
- Duration must be at least `MIN_FORGE_PERIOD` (144 blocks)
- User must have sufficient STX balance

**Actions:**
1. Transfers STX from user to contract
2. Mints equivalent Forge Tokens to user
3. Creates commitment bond record
4. Registers bond with user's bond list

### `redeem-commitment`
Redeems a matured commitment bond.

**Parameters:**
- `bond-id` (uint): The ID of the bond to redeem

**Returns:** Amount of STX redeemed (uint)

**Validations:**
- Bond must exist
- Bond must not be already redeemed
- Current block height must be >= maturity block height
- User must have sufficient Forge Tokens to burn

**Actions:**
1. Burns Forge Tokens from user
2. Transfers STX back to user
3. Marks bond as redeemed

### `transmit-tokens`
Transfers Forge Tokens between accounts.

**Parameters:**
- `token-amount` (uint): Amount of tokens to transfer
- `source` (principal): Source account
- `target` (principal): Destination account
- `memo-data` (optional buff 34): Optional memo

**Access:** Source must be tx-sender or MASTER_FORGER

### `master-redeem`
Administrative function to redeem any bond regardless of maturity.

**Parameters:**
- `staker` (principal): The staker's address
- `bond-id` (uint): The bond ID to redeem

**Access:** MASTER_FORGER only

**Use Case:** Emergency situations or special circumstances

## Read-Only Functions

### Token Information
- `get-forge-token-label`: Returns token name
- `get-forge-token-symbol`: Returns token symbol
- `get-forge-decimals`: Returns decimal places
- `get-forge-supply`: Returns total token supply
- `get-forge-balance`: Returns token balance for an address

### Bond Information
- `get-bond-details`: Retrieves details of a specific bond
- `get-staker-bonds`: Returns list of bond IDs for a staker
- `get-bond-index`: Returns the current bond index counter
- `is-bond-mature`: Checks if a bond is mature and unredeemed

### Blockchain Information
- `get-chain-height`: Returns current Stacks block height

## Usage Examples

### Creating a Bond
```clarity
;; Stake 1000 STX for 1000 blocks
(contract-call? .stakeforge forge-commitment u1000000000 u1000)
;; Returns: (ok { bond-id: u1, matures-at: u5000 })
```

### Checking Bond Status
```clarity
;; Check if bond is mature
(contract-call? .stakeforge is-bond-mature 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM u1)
;; Returns: true or false

;; Get bond details
(contract-call? .stakeforge get-bond-details 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM u1)
```

### Redeeming a Bond
```clarity
;; Redeem bond after maturity
(contract-call? .stakeforge redeem-commitment u1)
;; Returns: (ok u1000000000)
```

### Viewing Your Bonds
```clarity
;; Get all bond IDs for your address
(contract-call? .stakeforge get-staker-bonds tx-sender)
;; Returns: { bond-list: (list u1 u2 u3) }
```

## Security Considerations

1. **Time-Lock Protection**: Bonds cannot be redeemed before maturity (except by MASTER_FORGER)
2. **Double Redemption Prevention**: Bonds can only be redeemed once
3. **Token Burning Requirement**: Must have Forge Tokens to redeem STX
4. **Balance Checks**: All transfers validate sufficient balances
5. **Access Controls**: Master functions restricted to MASTER_FORGER

## Limitations

- Maximum of 100 bonds per staker due to list size constraints
- Minimum lock period of 144 blocks (~1 day)
- Bond IDs are sequential and globally unique
- Once deployed, MASTER_FORGER cannot be changed

## Block Time Reference

On the Stacks blockchain:
- 1 block ≈ 10 minutes
- 144 blocks ≈ 1 day
- 1008 blocks ≈ 1 week
- 4320 blocks ≈ 1 month

## Testing Recommendations

1. Test bond creation with various amounts and durations
2. Verify maturity calculations with different block heights
3. Test redemption before and after maturity
4. Verify token minting and burning mechanics
5. Test edge cases (zero amounts, maximum list size, etc.)
6. Test master-redeem functionality
7. Verify access controls on restricted functions