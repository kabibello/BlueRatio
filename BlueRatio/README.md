# AquaTerra: Bitcoin-Backed Ocean Current Synthetic Assets

## Overview

AquaTerra is a Clarity smart contract that implements a synthetic asset protocol where users can create and manage positions backed by Bitcoin (STX tokens) using ocean-themed terminology. The protocol allows users to "channel ocean current synthetic assets" by depositing STX tokens as collateral to mint synthetic positions tied to various ocean currents.

## Key Concepts

### Ocean Terminology Mapping
- **Navigator**: User/trader who creates positions
- **Harbor**: A user's collateralized position 
- **Current**: Synthetic asset type (e.g., different trading pairs)
- **Flow**: STX tokens used as collateral
- **Shares**: Synthetic asset units minted
- **Depth**: Price feed/oracle data for the synthetic asset
- **Tide Master**: Contract owner/administrator
- **Ocean Council**: Authorized governance members
- **Depth Readers**: Authorized oracle providers

## Core Features

### 1. Collateralized Position Management
- **Channel Current Shares**: Create new synthetic positions by depositing STX collateral
- **Strengthen Harbor**: Add additional collateral to existing positions
- **Release Current Shares**: Close positions and withdraw collateral

### 2. Oracle System
- **Depth Measurement**: Price feeds provided by authorized depth readers
- **Freshness Validation**: Price data expires after 180 blocks (~30 hours)
- **Multiple Readers**: Support for multiple authorized oracle providers

### 3. Governance & Administration
- **Ocean Council**: Multi-sig governance for protocol parameters
- **Tide Master**: Ultimate contract administrator
- **Emergency Controls**: Ability to pause operations ("calm waters")

### 4. Risk Management
- **Minimum Collateralization**: 125% collateral ratio required
- **Position Limits**: Min 0.75 STX, Max 150,000 STX per position
- **Time Locks**: 8-block delay (~80 minutes) before positions can be closed
- **Liquidation Protection**: Over-collateralization prevents liquidations

## Contract Constants

```clarity
min-depth-ratio: 125%              // Minimum collateralization ratio
min-channel-amount: 0.75 STX       // Minimum position size
max-channel-amount: 150,000 STX    // Maximum position size
tide-reading-blocks: 180           // Oracle data expiry (30 hours)
releasing-tide-cycle: 8            // Position close delay (80 minutes)
```

## Fee Structure

| Operation | Fee | Description |
|-----------|-----|-------------|
| Channeling | 0.35% | Fee when opening positions |
| Releasing | 0.20% | Fee when closing positions |
| Turbulence Penalty | 4.00% | Penalty for forced liquidations |

*Note: Fees are collected in the ocean treasury and can be adjusted by governance*

## Usage Examples

### Opening a Position (Channel Current Shares)

```clarity
;; Open a position with 1000 STX collateral for 800 synthetic shares
(contract-call? .aquaterra channel-current-shares "BTC-USD" u1000000000 u800000000)
```

### Adding Collateral (Strengthen Harbor)

```clarity
;; Add 500 STX to existing position
(contract-call? .aquaterra strengthen-harbor "BTC-USD" u500000000)
```

### Closing a Position (Release Current Shares)

```clarity
;; Close 400 shares from position
(contract-call? .aquaterra release-current-shares "BTC-USD" u400000000)
```

### Checking Position Status

```clarity
;; View your harbor details
(contract-call? .aquaterra get-navigator-harbor tx-sender "BTC-USD")
```

## Administrative Functions

### Setting Up Ocean Currents

```clarity
;; Establish a new synthetic asset type
(contract-call? .aquaterra establish-current "ETH-USD" u100)
```

### Managing Oracle Providers

```clarity
;; Add authorized depth reader (oracle)
(contract-call? .aquaterra certify-depth-reader 'SP1234...ORACLE)

;; Update price data
(contract-call? .aquaterra measure-depth "BTC-USD" u4500000000000)
```

### Governance Controls

```clarity
;; Add ocean council member
(contract-call? .aquaterra appoint-ocean-councilor 'SP5678...COUNCIL)

;; Update protocol fees
(contract-call? .aquaterra adjust-ocean-tributes u50 u30 u500)

;; Emergency pause
(contract-call? .aquaterra set-waters-state true)
```

## Security Features

### 1. Access Controls
- **Tide Master**: Full administrative control
- **Ocean Council**: Governance parameter updates
- **Depth Readers**: Oracle data provision only
- **Navigators**: Can only manage their own positions

### 2. Risk Mitigations
- **Over-collateralization**: 125% minimum ratio prevents most liquidations
- **Time delays**: Prevents flash loan attacks
- **Position limits**: Caps maximum exposure
- **Fresh oracles**: Ensures price data isn't stale

### 3. Emergency Measures
- **Waters Calm**: Global pause functionality
- **Councilor Dismissal**: Ability to remove compromised governance members
- **Treasury Drainage**: Emergency fund recovery

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| u400 | `err-master-only` | Function restricted to tide master |
| u401 | `err-insufficient-flow` | Not enough STX balance/collateral |
| u402 | `err-minimum-channel` | Position below minimum size |
| u403 | `err-maximum-channel` | Position above maximum size |
| u404 | `err-invalid-current` | Unsupported synthetic asset |
| u405 | `err-unstable-depth` | Oracle price too stale |
| u406 | `err-harbor-not-found` | Position doesn't exist |
| u407 | `err-unauthorized-navigator` | Access denied |
| u408 | `err-stagnant-tide` | Price data expired |
| u409 | `err-current-blocked` | Asset trading disabled |
| u410 | `err-harbor-still-flowing` | Position cannot be closed yet |
| u414 | `err-waters-calm` | Protocol paused |
| u415 | `err-tide-cycle` | Time lock not satisfied |

## Architecture

### Data Structures

1. **User Harbors**: Track individual positions per user per asset
2. **Current Aggregates**: Track total protocol metrics per asset
3. **Current Depths**: Store oracle price data with timestamps
4. **Supported Currents**: Whitelist of tradeable synthetic assets
5. **Authorization Maps**: Track governance and oracle permissions

### Key Calculations

1. **Collateralization Ratio**: `(flow_amount * 100) / (share_amount * current_depth)`
2. **Proportional Release**: `(shares_to_release / total_shares) * total_flow`
3. **Fee Calculation**: `(amount * fee_basis_points) / 10000`

## Deployment Checklist

- [ ] Deploy contract with appropriate tide master
- [ ] Establish initial ocean currents (synthetic assets)
- [ ] Certify initial depth readers (oracles)
- [ ] Appoint ocean council members
- [ ] Set initial price feeds
- [ ] Test position opening/closing flows
- [ ] Verify fee collection and treasury functions

## Integration Guide

### For Frontend Applications
1. Query supported currents before showing trading pairs
2. Check current depths for fresh price data
3. Calculate required collateral using depth ratios
4. Display position details from user harbors
5. Handle time delays for position management

### For Oracle Providers
1. Register as authorized depth reader
2. Provide regular price updates within 30-hour windows
3. Monitor for depth reading authorization status
4. Implement failsafe for oracle connectivity issues

### For Governance
1. Monitor protocol health via aggregate data
2. Adjust fees based on usage and market conditions
3. Add/remove oracle providers as needed
4. Use emergency pause only when necessary