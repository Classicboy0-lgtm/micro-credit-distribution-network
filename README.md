# Micro-Credit Distribution Network

A decentralized low-collateral micro-lending system designed for emerging markets, powered by Stacks blockchain and Clarity smart contracts.

## Overview

The Micro-Credit Distribution Network provides accessible micro-lending services with minimal collateral requirements. The system features on-chain reputation scoring, automated repayment schedules, and transparent credit management—all designed to increase financial inclusion in underserved markets.

## Features

### Core Functionality
- **Low-Collateral Loans**: Create loan positions with minimal collateral (as low as 10% of loan amount)
- **Flexible Loan Terms**: Support for various loan amounts and repayment periods
- **Automated Repayments**: Schedule-based repayment tracking with automated processing
- **On-Chain Reputation**: Dynamic reputation scoring based on repayment history
- **Penalty System**: Automated penalties for late or missed payments
- **Loan Status Tracking**: Real-time monitoring of all active, repaid, and defaulted loans

### Reputation System
- Initial reputation score: 500 (neutral)
- Range: 0 (worst) to 1000 (excellent)
- Score increases with successful repayments
- Score decreases with late payments or defaults
- Better reputation enables access to larger loan amounts

## Smart Contracts

### credit-core.clar
The main contract handling all lending operations:
- Loan position creation and management
- Repayment processing and tracking
- Reputation score calculation and updates
- Penalty application for delinquent accounts
- Collateral management and liquidation

## Technical Details

### Technology Stack
- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest + Clarinet SDK

### Loan Parameters
- Minimum loan amount: 100 STX
- Maximum loan amount: 50,000 STX (reputation-dependent)
- Minimum collateral: 10% of loan amount
- Maximum loan term: 365 days
- Interest rate: 5-20% (reputation-based)

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js and npm

### Installation

```bash
# Clone the repository
git clone <repository-url>
cd micro-credit-distribution-network

# Install dependencies
npm install
```

### Running Tests

```bash
# Run contract checks
clarinet check

# Run test suite
npm test
```

### Deployment

```bash
# Deploy to devnet
clarinet integrate

# Deploy to testnet (configure settings/Testnet.toml first)
clarinet deploy --testnet
```

## Usage Example

### Creating a Loan
```clarity
;; Request a 1000 STX loan for 180 days with 100 STX collateral
(contract-call? .credit-core create-loan u1000000000 u180 u100000000)
```

### Making a Repayment
```clarity
;; Make a repayment of 200 STX for loan ID 1
(contract-call? .credit-core make-repayment u1 u200000000)
```

### Checking Reputation
```clarity
;; Get reputation score for an address
(contract-call? .credit-core get-reputation tx-sender)
```

## Project Structure

```
micro-credit-distribution-network/
├── contracts/
│   └── credit-core.clar          # Core lending logic
├── tests/
│   └── credit-core.test.ts       # Contract tests
├── settings/
│   ├── Devnet.toml               # Development network config
│   ├── Testnet.toml              # Testnet config
│   └── Mainnet.toml              # Mainnet config
├── Clarinet.toml                 # Project configuration
├── package.json                  # Node dependencies
└── README.md                     # This file
```

## Security Considerations

- All monetary values use microunits (1 STX = 1,000,000 micro-STX)
- Collateral is locked in the contract until loan is fully repaid
- Only loan creators can make repayments on their loans
- Contract owner can pause operations in emergencies
- Reputation scores cannot be manually manipulated

## Contributing

Contributions are welcome! Please ensure all tests pass before submitting a pull request.

## License

MIT License

## Contact

For questions or support, please open an issue on GitHub.
