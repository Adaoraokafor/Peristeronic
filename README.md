# Peristeronic Weather Derivatives Protocol

A decentralized weather derivatives platform built on the Stacks blockchain, enabling agricultural and energy sector participants to hedge against weather-related risks through smart contract-based financial instruments.

## Overview

Peristeronic introduces a novel DeFi primitive that brings traditional weather derivatives on-chain, providing transparent, trustless, and automated risk management solutions. The protocol enables participants to create, trade, and settle weather-based options contracts using real-world weather data verified by authorized oracles.

### Key Features

- **Weather-Based Financial Instruments**: Create call and put options based on temperature, rainfall, wind speed, and solar radiation
- **Decentralized Oracle Network**: Multi-oracle system with reputation scoring and dispute resolution
- **Collateralized Protection**: 150% over-collateralization ensures contract security
- **Automated Settlement**: Smart contract-based payout calculations eliminate counterparty risk
- **Liquidation Mechanism**: Protects the protocol from undercollateralized positions
- **Dispute Resolution**: Built-in governance for contested settlements

## Protocol Architecture

### Core Components

#### 1. Weather Contracts

Weather derivatives are financial instruments that pay out based on weather metrics at specific locations. The protocol supports:

**Contract Types:**
- **Call Options**: Profit when the weather metric exceeds the strike value (e.g., temperature above 35°C)
- **Put Options**: Profit when the weather metric falls below the strike value (e.g., rainfall below 50mm)

**Supported Weather Metrics:**
- Temperature (in basis points)
- Rainfall (in millimeters)
- Wind Speed (in km/h)
- Solar Radiation (in W/m²)

#### 2. Oracle System

The protocol relies on authorized oracles to provide accurate weather data:

- **Authorization**: Only approved oracles can submit data feeds
- **Reputation Scoring**: Oracles earn reputation (0-10000 basis points) based on accuracy
- **Staleness Protection**: Data older than 7 days is rejected
- **Confidence Metrics**: Each data point includes confidence scores
- **Dispute Mechanism**: Settlements can be challenged within 24 hours

#### 3. Collateral Management

Sellers must maintain healthy collateral ratios:

- **Initial Collateral**: 150% of notional amount
- **Liquidation Threshold**: 120% collateral ratio
- **Liquidation Penalty**: 5% of collateral to liquidators
- **Dynamic Management**: Sellers can add collateral to avoid liquidation

## Contract Workflow

### Creating a Weather Contract

1. **Buyer** initiates contract creation with:
   - Contract type (call/put)
   - Weather metric and location
   - Strike value and notional amount
   - Contract duration (7-365 days)
   - Premium amount
   - Selected oracle
   - Identified seller

2. **Buyer** pays premium upfront (locked in contract)

3. **Seller** deposits 150% collateral (notional × 1.5)

4. **Contract** becomes active and tracks weather data

### Settlement Process

1. **Contract Expiration**: After the duration expires, settlement can be triggered

2. **Oracle Settlement**: The designated oracle submits final weather data

3. **Payout Calculation**:
   - **Call Options**: `payout = (settlement_value - strike_value) / strike_value × notional` if settlement > strike
   - **Put Options**: `payout = (strike_value - settlement_value) / strike_value × notional` if settlement < strike

4. **Fund Distribution**:
   - Buyer receives calculated payout (if profitable)
   - Seller receives remaining collateral
   - Seller receives premium minus 2.5% protocol fee
   - Protocol fee sent to treasury

### Dispute Resolution

If either party believes the settlement is incorrect:

1. **Dispute Period**: 24 hours (144 blocks) after settlement
2. **Dispute Submission**: Buyer or seller can dispute with reason
3. **Oracle Penalty**: Disputed oracle loses 500 reputation points
4. **Admin Resolution**: Contract owner reviews and resolves dispute
5. **Re-settlement**: New settlement value applied, payout recalculated

## Use Cases

### Agriculture Sector

**Crop Insurance Alternative**

Farmers can hedge against adverse weather conditions:

- **Drought Protection**: Buy put options on rainfall with strike below seasonal average
- **Heat Stress Protection**: Buy call options on temperature with strike above crop tolerance
- **Frost Protection**: Buy put options on temperature with strike at freezing point

**Example**: A corn farmer in Iowa expects 100mm of rainfall in July. They buy a put option with:
- Strike: 100mm rainfall
- Premium: 5 STX
- Notional: 1000 STX
- If actual rainfall is 60mm, payout = (100-60)/100 × 1000 = 400 STX

### Energy Sector

**Renewable Energy Revenue Protection**

Energy producers can hedge production variability:

- **Solar Farm Operators**: Buy put options on solar radiation to hedge cloudy periods
- **Wind Farm Operators**: Buy put options on wind speed to hedge calm periods
- **Utility Companies**: Buy call options on temperature to hedge cooling demand spikes

**Example**: A solar farm operator expects average 800 W/m² solar radiation. They buy a put option with:
- Strike: 800 W/m²
- Premium: 10 STX
- Notional: 5000 STX
- If radiation drops to 600 W/m², payout = (800-600)/800 × 5000 = 1250 STX

### Speculation & Market Making

**Weather Trading**

Sophisticated participants can:

- **Arbitrage**: Exploit pricing inefficiencies between locations
- **Spread Trading**: Trade temperature differentials between regions
- **Volatility Trading**: Sell options during stable weather periods
- **Market Making**: Provide liquidity by taking both sides of contracts

## Technical Specifications

### Constants

```clarity
PROTOCOL-FEE: 250 basis points (2.5%)
COLLATERAL-RATIO: 15000 basis points (150%)
LIQUIDATION-THRESHOLD: 12000 basis points (120%)
LIQUIDATION-PENALTY: 500 basis points (5%)
MIN-CONTRACT-DURATION: 7 days (blocks)
MAX-CONTRACT-DURATION: 365 days (blocks)
ORACLE-DISPUTE-WINDOW: 144 blocks (~24 hours)
MAX-ORACLE-STALENESS: 1008 blocks (~7 days)
```

### Data Structures

**Weather Contract**
```clarity
{
  contract-type: string,
  weather-metric: string,
  location-id: string,
  strike-value: uint,
  premium: uint,
  notional-amount: uint,
  start-block: uint,
  expiry-block: uint,
  buyer: principal,
  seller: principal,
  oracle: principal,
  settled: bool,
  settlement-value: optional uint,
  settlement-block: optional uint,
  disputed: bool,
  payout-claimed: bool
}
```

**Oracle Data Feed**
```clarity
{
  value: uint,
  timestamp: uint,
  data-points: uint,
  confidence: uint
}
```

**Authorized Oracle**
```clarity
{
  active: bool,
  reputation-score: uint,
  total-feeds: uint,
  successful-settlements: uint,
  disputed-settlements: uint
}
```

## Public Functions

### Contract Management

**`create-weather-contract`**
Creates a new weather derivative contract with specified parameters.

**Parameters:**
- `contract-type`: "call" or "put"
- `weather-metric`: metric type
- `location-id`: standardized location identifier
- `strike-value`: strike price in basis points
- `premium`: premium amount in STX
- `notional-amount`: contract size in STX
- `duration-blocks`: contract duration
- `oracle`: authorized oracle principal
- `seller`: seller's principal

**Returns:** Contract ID

---

**`settle-contract`**
Settles an expired contract using oracle data.

**Parameters:**
- `contract-id`: unique contract identifier

**Returns:** Settlement value

**Authorization:** Must be called by designated oracle

---

**`claim-payout`**
Distributes funds after settlement to buyer and seller.

**Parameters:**
- `contract-id`: unique contract identifier

**Returns:** Payout amount

**Authorization:** Can be called by anyone after settlement

---

**`dispute-settlement`**
Initiates a dispute on a settled contract.

**Parameters:**
- `contract-id`: unique contract identifier
- `reason`: dispute reason (max 200 chars)

**Returns:** Success boolean

**Authorization:** Must be buyer or seller, within dispute window

---

**`resolve-dispute`**
Admin function to resolve disputes with corrected settlement.

**Parameters:**
- `contract-id`: unique contract identifier
- `new-settlement-value`: corrected weather value

**Returns:** Success boolean

**Authorization:** Contract owner only

### Collateral Management

**`add-collateral`**
Allows sellers to add additional collateral to their position.

**Parameters:**
- `contract-id`: unique contract identifier
- `amount`: additional collateral in STX

**Returns:** Success boolean

**Authorization:** Must be contract seller

---

**`liquidate-position`**
Liquidates undercollateralized positions.

**Parameters:**
- `contract-id`: unique contract identifier

**Returns:** Liquidation penalty amount

**Authorization:** Can be called by anyone if position is liquidatable

### Oracle Management

**`add-oracle`**
Authorizes a new oracle to submit data feeds.

**Parameters:**
- `oracle`: oracle's principal address

**Returns:** Success boolean

**Authorization:** Contract owner only

---

**`remove-oracle`**
Deauthorizes an oracle from submitting data.

**Parameters:**
- `oracle`: oracle's principal address

**Returns:** Success boolean

**Authorization:** Contract owner only

---

**`update-oracle-data`**
Submits new weather data to the protocol.

**Parameters:**
- `metric`: weather metric type
- `location`: location identifier
- `value`: current metric value
- `data-points`: number of averaged data points
- `confidence`: confidence score (0-10000)

**Returns:** Success boolean

**Authorization:** Must be authorized oracle

## Read-Only Functions

**`get-contract`**
Retrieves complete contract details.

**`get-position`**
Returns seller's collateral position details.

**`get-oracle-info`**
Returns oracle authorization and reputation data.

**`get-oracle-data`**
Returns latest weather data for specific metric/location.

**`is-oracle-data-fresh`**
Checks if oracle data is within staleness threshold.

**`get-dispute`**
Returns dispute details for a contract.

**`get-total-value-locked`**
Returns protocol's total value locked.

**`get-protocol-stats`**
Returns overall protocol statistics.

**`calculate-potential-payout`**
Calculates theoretical payout for given parameters.

**`is-contract-expired`**
Checks if a contract has reached expiry.

**`get-collateral-health`**
Returns collateral ratio and liquidation status.

## Security Features

### Multi-Layer Protection

**1. Over-Collateralization**
- Sellers must maintain 150% collateral ratio
- Automatic liquidation at 120% threshold
- Protects buyers from seller default

**2. Oracle Security**
- Authorization system prevents malicious data
- Reputation scoring incentivizes accuracy
- Dispute mechanism for contested data
- Staleness checks prevent outdated information

**3. Access Controls**
- Role-based permissions for sensitive functions
- Owner-only admin functions
- Oracle-only settlement functions
- Party-specific claim functions

**4. Economic Security**
- Protocol fees create sustainable revenue
- Liquidation penalties incentivize healthy positions
- Premium pre-payment eliminates buyer default risk

**5. Emergency Controls**
- Protocol pause functionality
- Admin dispute resolution
- Oracle authorization management

### Error Handling

The contract implements comprehensive error codes (18 distinct errors) covering:

- Authorization failures
- Invalid parameters
- State validation errors
- Timing violations
- Fund transfer failures
- Data staleness issues

## Gas Optimization

### Efficient Design Patterns

**1. Minimal Storage Operations**
- Single map-set operations where possible
- Batch updates in single transactions
- Optimized data structure sizes

**2. Computation Efficiency**
- Pre-calculated basis point conversions
- Minimal branching logic
- Reusable calculation functions

**3. Read Optimization**
- Indexed map lookups
- Optional types to reduce storage
- Read-only functions for queries

## Governance

### Protocol Parameters

Contract owner can manage:

- Oracle authorization and removal
- Protocol treasury address
- Emergency protocol pause
- Dispute resolution
- Parameter adjustments (future upgrade)

### Decentralization Roadmap

**Phase 1 (Current)**: Owner-controlled governance
- Owner manages oracles
- Owner resolves disputes
- Emergency controls

**Phase 2 (Future)**: DAO Governance
- Token-based voting for oracle authorization
- Community dispute resolution
- Decentralized parameter updates

**Phase 3 (Future)**: Fully Autonomous
- Algorithmic oracle selection
- Automated dispute resolution via additional oracles
- Self-adjusting protocol parameters

## Integration Guide

### For Buyers

```clarity
;; Create a temperature call option
(contract-call? .peristeronic create-weather-contract
  "call"                    ;; contract type
  "temperature"             ;; metric
  "US-IOWA-CORN-BELT"      ;; location
  u35000                    ;; 35°C strike (in basis points)
  u100                      ;; 100 STX premium
  u10000                    ;; 10000 STX notional
  u720                      ;; 5 days duration
  'SP1234...ORACLE         ;; oracle address
  'SP5678...SELLER         ;; seller address
)

;; After expiry and settlement, claim payout
(contract-call? .peristeronic claim-payout u1)
```

### For Sellers

```clarity
;; Buyer creates contract, seller's collateral is automatically locked

;; Add more collateral if needed
(contract-call? .peristeronic add-collateral u1 u5000)

;; After settlement, payout is automatically distributed via claim-payout
```

### For Oracles

```clarity
;; Submit weather data regularly
(contract-call? .peristeronic update-oracle-data
  "temperature"             ;; metric
  "US-IOWA-CORN-BELT"      ;; location
  u32500                    ;; 32.5°C current value
  u24                       ;; 24 hourly readings averaged
  u9500                     ;; 95% confidence
)

;; Settle contract at expiry
(contract-call? .peristeronic settle-contract u1)
```

## Ecosystem Impact

### Market Opportunities

**Total Addressable Market**
- Global weather derivatives market: $12+ billion annually
- Agricultural insurance market: $35+ billion
- Renewable energy hedging: Growing rapidly with clean energy adoption

**Blockchain Advantages**
- **Transparency**: All settlements verifiable on-chain
- **Accessibility**: Global participation without intermediaries
- **Efficiency**: Automated execution reduces costs by 60-80%
- **Composability**: Integration with DeFi protocols for enhanced utility

### Future Enhancements

**Phase 1: Core Protocol (Current)**
- Basic weather derivatives functionality
- Single oracle per contract
- Manual dispute resolution

**Phase 2: Advanced Features**
- Multi-oracle consensus for settlement
- Automated market making (AMM) for contracts
- Secondary market for contract trading
- Cross-chain oracle integration

**Phase 3: Ecosystem Expansion**
- Integration with parametric insurance protocols
- Yield farming with weather contracts
- Synthetic weather indices
- Mobile app for farmers
- IoT weather station integration

**Phase 4: Institutional Grade**
- Regulatory compliance tools
- Institutional custody integration
- Advanced analytics dashboard
- API for traditional financial systems

## Risk Disclosure

### Participant Risks

**For Buyers:**
- Premium is lost if contract doesn't pay out
- Oracle manipulation risk (mitigated by reputation system)
- Smart contract risk (code audits recommended)

**For Sellers:**
- Unlimited liability up to notional amount
- Liquidation risk if collateral ratio drops
- Weather volatility can cause significant losses

**For Oracles:**
- Reputation loss from disputes
- Responsibility for accurate data provision
- Potential liability for systematic errors

### Protocol Risks

- Smart contract vulnerabilities
- Oracle collusion or failure
- Extreme weather events causing mass payouts
- Blockchain network congestion during critical periods