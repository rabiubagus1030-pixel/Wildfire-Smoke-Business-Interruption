# Wildfire Smoke Business Interruption

A parametric business interruption insurance system built on Stacks blockchain that provides coverage based on wildfire smoke exposure measured through PM2.5/AQI exceedance duration.

## Overview

This project implements a decentralized parametric insurance solution for businesses affected by wildfire smoke events. The system automatically triggers payouts based on objective air quality measurements without requiring traditional claims processing.

### Problem Statement

Wildfires produce harmful smoke that can force business closures, reduce customer traffic, and create health hazards for employees. Traditional business interruption insurance requires lengthy claims processes and subjective loss assessments. This solution provides immediate, objective, and transparent coverage based on measurable air quality deterioration.

## System Architecture

The system consists of three interconnected smart contracts:

### 1. Air Quality Oracle (`airquality-oracle`)

**Purpose**: Provides reliable air quality data by fusing multiple data sources.

**Key Features**:
- Ingests PM2.5 data from EPA and World Air Quality Index (WAQI) sources
- Integrates satellite Aerosol Optical Depth (AOD) measurements
- Applies calibration algorithms to ensure data accuracy
- Maintains historical air quality records
- Provides data verification and validation mechanisms

**Data Sources**:
- EPA monitoring stations
- WAQI global air quality network
- Satellite AOD measurements

### 2. Exceedance Engine (`exceedance-engine`)

**Purpose**: Calculates exposure metrics based on air quality exceedance events.

**Key Features**:
- Monitors AQI levels against the critical threshold (AQI > 200)
- Counts cumulative hours of exceedance events
- Computes population-weighted exposure metrics
- Tracks exposure within defined geographic radii
- Generates exposure reports for policy periods

**Threshold Logic**:
- AQI > 200 represents "Very Unhealthy" air quality
- Each hour above threshold contributes to exposure calculation
- Population density weighting ensures accurate impact assessment

### 3. Business Interruption Payouts (`bi-payouts`)

**Purpose**: Manages insurance policies and automated payout distribution.

**Key Features**:
- Policy registration and management
- Payout ladder configuration based on exposure-hours
- Geographic radius definition for coverage area
- Automated payout calculation and execution
- Policy period tracking and settlement
- Claims history and audit trail

**Payout Structure**:
- Tiered payout system based on cumulative exposure-hours
- Higher exposure levels trigger larger payouts
- Transparent, predetermined payout schedule
- No claims filing required - fully automated

## How It Works

1. **Policy Creation**: Businesses purchase parametric insurance policies specifying:
   - Coverage location (coordinates)
   - Coverage radius
   - Policy period (start/end dates)
   - Coverage amount and payout tiers

2. **Continuous Monitoring**: The system continuously:
   - Receives air quality data through the oracle
   - Calculates AQI exceedance events
   - Tracks cumulative exposure-hours

3. **Automatic Settlement**: At policy expiration:
   - Total exposure-hours are calculated
   - Payout tier is determined
   - Funds are automatically transferred to policyholder

## Benefits

### For Businesses
- **Rapid Payouts**: No claims process, automatic settlement
- **Objective Triggers**: Based on verifiable air quality data
- **Predictable Coverage**: Clear payout tiers and conditions
- **Transparent**: All logic on-chain and auditable

### For Insurers
- **Reduced Administrative Costs**: No claims adjusters needed
- **Eliminate Fraud**: Payouts based on objective data
- **Risk Modeling**: Historical data for accurate pricing
- **Automated Operations**: Smart contracts handle execution

## Use Cases

- **Retail Businesses**: Coverage for reduced foot traffic during smoke events
- **Restaurants & Hospitality**: Protection against forced closures
- **Outdoor Recreation**: Compensation for cancelled activities
- **Tourism Operations**: Coverage for reduced visitor numbers
- **Manufacturing**: Protection against production shutdowns

## Technical Stack

- **Blockchain**: Stacks (Bitcoin L2)
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Data Integration**: Oracle-based air quality feeds

## Contract Specifications

### Air Quality Oracle
- Multi-source data validation
- Calibration and normalization
- Data freshness guarantees
- Geographic coverage tracking

### Exceedance Engine
- Real-time AQI monitoring
- Hourly granularity tracking
- Population-weighted calculations
- Geographic boundary enforcement

### BI Payouts
- Flexible payout ladder configuration
- Multi-policy support
- Automated settlement logic
- Audit and reporting capabilities

## Getting Started

### Prerequisites
- Clarinet installed
- Stacks wallet
- Basic understanding of Clarity smart contracts

### Development Setup

```bash
# Clone the repository
git clone https://github.com/rabiubagus1030-pixel/Wildfire-Smoke-Business-Interruption.git

# Navigate to project directory
cd Wildfire-Smoke-Business-Interruption

# Check contract syntax
clarinet check

# Run tests
clarinet test
```

### Contract Deployment

```bash
# Deploy to devnet
clarinet integrate

# Deploy to testnet
clarinet deploy --testnet

# Deploy to mainnet
clarinet deploy --mainnet
```

## Testing

The project includes comprehensive test suites for:
- Oracle data ingestion and validation
- Exceedance calculation accuracy
- Payout tier determination
- Edge cases and boundary conditions

```bash
# Run all tests
clarinet test

# Run specific test file
clarinet test tests/airquality-oracle_test.ts
```

## Security Considerations

- **Oracle Reliability**: Multiple data sources with validation
- **Time Synchronization**: Block height-based timing
- **Fund Safety**: Secure custody of policy premiums
- **Access Control**: Proper authorization for administrative functions
- **Data Integrity**: Cryptographic verification of data feeds

## Roadmap

### Phase 1 (Current)
- Core contract implementation
- Basic oracle integration
- Simple payout logic

### Phase 2 (Planned)
- Enhanced data source integration
- Advanced risk modeling
- Dynamic premium pricing
- Mobile interface

### Phase 3 (Future)
- Multi-peril coverage (heat, storms)
- Reinsurance protocols
- Cross-chain integration
- DAO governance

## Contributing

Contributions are welcome! Please read our contributing guidelines and submit pull requests for any enhancements.

## License

MIT License - See LICENSE file for details

## Contact & Support

- **Project Repository**: https://github.com/rabiubagus1030-pixel/Wildfire-Smoke-Business-Interruption
- **Documentation**: [Link to docs]
- **Issues**: Please report bugs via GitHub Issues

## Acknowledgments

- Stacks Foundation for blockchain infrastructure
- Hiro for Clarinet development tools
- EPA and WAQI for air quality data
- Open source community

---

**Disclaimer**: This is experimental software. Use at your own risk. Parametric insurance may not cover all business losses. Consult with insurance professionals before relying on this system for commercial purposes.
