# 🌱 EcoVault Finance Protocol

> **Decentralized Crowdfunding Platform for Climate & Social Impact Projects**

[![Solidity](https://img.shields.io/badge/Solidity-0.8.20+-363636?style=for-the-badge&logo=solidity)](https://soliditylang.org/)
[![Foundry](https://img.shields.io/badge/Built%20with-Foundry-ff69b4?style=for-the-badge)](https://getfoundry.sh/)
[![EIP-2535](https://img.shields.io/badge/EIP--2535-Diamond%20Proxy-blueviolet?style=for-the-badge)](https://eips.ethereum.org/EIPS/eip-2535)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg?style=for-the-badge)](https://opensource.org/licenses/MIT)
[![Chainlink](https://img.shields.io/badge/Powered%20by-Chainlink-375BD2?style=for-the-badge&logo=chainlink)](https://chain.link/)

---

## 📖 Table of Contents

- [Overview](#-overview)
- [Key Features](#-key-features)
- [Architecture](#-architecture)
- [Getting Started](#-getting-started)
- [API Documentation](#-api-documentation)
- [Smart Contract Endpoints](#-smart-contract-endpoints)
- [Usage Examples](#-usage-examples)
- [Technologies](#-technologies-used)
- [Testing](#-testing)
- [Contributing](#-contributing)
- [License](#-license)

---

## 🌍 Overview

**EcoVault Finance** is a next-generation decentralized crowdfunding platform built on Ethereum, designed specifically for climate action and social impact projects. By leveraging the **EIP-2535 Diamond Proxy Standard**, the platform achieves unparalleled modularity, upgradeability, and gas efficiency.

### The Problem We Solve

Traditional crowdfunding platforms suffer from:
- ❌ High platform fees (5-10%)
- ❌ Geographic restrictions
- ❌ Lack of transparency in fund usage
- ❌ Limited donor governance
- ❌ No verification of project completion

### Our Solution

EcoVault Finance provides:
- ✅ **Zero platform fees** (only gas costs)
- ✅ **Global accessibility** (permissionless, borderless)
- ✅ **Milestone-based funding** (pay-as-you-deliver)
- ✅ **DAO governance** (donors vote on fund releases)
- ✅ **Oracle-verified evidence** (proof of work completion)
- ✅ **Decentralized identity** (KYC/KYB via ONCHAINID)

---

## ✨ Key Features

### 🏗️ **Modular Architecture (EIP-2535 Diamond)**
- Upgradeable without redeploying the entire system
- Add/remove features seamlessly
- Gas-efficient function routing
- Single contract address for all interactions

### 🆔 **Decentralized Identity (ONCHAINID)**
- **KYC (Know Your Customer)**: For individual donors
- **KYB (Know Your Business)**: For campaign creators
- ERC-734/ERC-735 compliant
- Privacy-preserving claims system
- Trusted issuer verification

### 💰 **Milestone-Based Funding**
- Funds locked until milestones are completed
- Evidence submission required for each milestone
- DAO voting on milestone approvals
- Automatic refunds if campaign fails

### 🗳️ **DAO Governance**
- Proportional voting power based on donations
- On-chain voting for milestone approvals
- Community-driven decision making
- Tier-based membership system

### 🤖 **Chainlink Automation**
- Automatic campaign finalization at deadline
- Scheduled milestone reviews
- Oracle-based evidence verification
- AI-powered proof of work validation

### 🔒 **Enhanced Security**
- OpenZeppelin battle-tested contracts
- Reentrancy protection
- Access control modifiers
- Pull-over-push payment pattern

### 🌐 **Multi-Token Support**
- Native ETH donations
- Any ERC-20 token support
- Configurable per campaign
- Automatic token handling

---

## 🏛️ Architecture

### System Design

```
┌─────────────────────────────────────────────────────────────┐
│                    Diamond Proxy (EIP-2535)                  │
│                  Single Entry Point Contract                 │
└─────────────────────┬───────────────────────────────────────┘
                      │
         ┌────────────┼────────────┬─────────────┐
         │            │            │             │
    ┌────▼────┐  ┌───▼────┐  ┌───▼────┐   ┌────▼─────┐
    │Identity │  │Campaign│  │Campaign│   │Management│
    │ Facet   │  │Factory │  │Instance│   │  Facet   │
    └────┬────┘  └───┬────┘  └───┬────┘   └────┬─────┘
         │           │            │             │
         └───────────┴────────────┴─────────────┘
                      │
         ┌────────────┴────────────┐
         │                         │
    ┌────▼─────┐            ┌─────▼────┐
    │ONCHAINID │            │Chainlink │
    │ Identity │            │ Oracles  │
    └──────────┘            └──────────┘
```

### Contract Structure

**Core Contracts:**
- **Diamond.sol**: Main proxy contract (all interactions start here)
- **LibAppStorage.sol**: Shared storage library (state management)
- **CampaignInstance.sol**: Individual campaign logic (minimal proxies)

**Facets (Pluggable Modules):**
- **IdentityFacet.sol**: User registration & KYC/KYB verification
- **CampaignFactoryFacet.sol**: Campaign deployment
- **CampaignManagementFacet.sol**: Cross-campaign coordination, DAO voting
- **DiamondCutFacet.sol**: System upgrades & facet management

**Key Design Patterns:**
- **Diamond Proxy**: Modular upgradeable architecture
- **Minimal Proxy (EIP-1167)**: Gas-efficient campaign deployment
- **Diamond Storage**: Conflict-free shared state
- **Pull Payment**: Secure fund withdrawals

---

## 🚀 Getting Started

### Prerequisites

- **Git**: Version control
- **Foundry**: Solidity development toolkit
  ```bash
  curl -L https://foundry.paradigm.xyz | bash
  foundryup
  ```
- **Node.js** (optional): For frontend integration

### Installation

```bash
# 1. Clone the repository
git clone https://github.com/EcoVault-Finance/core-contracts.git
cd core-contracts

# 2. Install dependencies
forge install

# 3. Build contracts
forge build

# 4. Run tests
forge test -vvv
```

### Environment Setup

Create a `.env` file in the root directory:

```bash
# Network RPC URLs
SEPOLIA_RPC_URL=https://eth-sepolia.g.alchemy.com/v2/YOUR_API_KEY
MAINNET_RPC_URL=https://eth-mainnet.g.alchemy.com/v2/YOUR_API_KEY

# Deployer Wallet
DEPLOYER_PRIVATE_KEY=0xYourPrivateKey

# Verification
ETHERSCAN_API_KEY=YOUR_ETHERSCAN_API_KEY

# Chainlink (Sepolia Testnet)
LINK_TOKEN_ADDRESS=0x779877A7B0D9E8603169DdbD7836e478b4624789
AUTOMATION_REGISTRAR_ADDRESS=0x9806cf6fBc89aBF286e8140C42174B94DfC62AAd
AUTOMATION_REGISTRY_ADDRESS=0x86EFBD0b6736Bed994962f9797049422A3A8E8Ad

# Identity Factory
IDENTITY_FACTORY_ADDRESS=0xYourDeployedFactoryAddress
```

### Deployment

```bash
# Deploy to local testnet (Anvil)
anvil  # In separate terminal
forge script script/DeployDiamond.s.sol --rpc-url http://localhost:8545 --broadcast

# Deploy to Sepolia
forge script script/DeployDiamond.s.sol \
  --rpc-url $SEPOLIA_RPC_URL \
  --private-key $DEPLOYER_PRIVATE_KEY \
  --broadcast \
  --verify \
  --etherscan-api-key $ETHERSCAN_API_KEY
```

---

## 📡 API Documentation

### Base URL

All interactions occur through the **Diamond Proxy Contract**:

```
Sepolia Testnet: 0xYourDiamondProxyAddress
Mainnet: 0xYourMainnetDiamondAddress
```

### Authentication

- **No API keys required** (blockchain-based authentication)
- **Wallet signatures** authenticate all transactions
- **ONCHAINID claims** authorize privileged operations

### Rate Limits

- Determined by blockchain block time (~12 seconds on Ethereum)
- Gas limits per block (~30M gas on mainnet)
- No external rate limiting

---

## 🔌 Smart Contract Endpoints

### Identity Management

#### `POST registerUser()`

**Description:** Registers a new user by deploying an ONCHAINID identity contract.

**Request:**
```solidity
// No parameters - msg.sender is the user
registerUser()
```

**Response:**
```solidity
address identityContract  // Address of deployed identity contract
```

**Events Emitted:**
```solidity
event IdentityRegistered(
    address indexed user,
    address indexed identityContract
)
```

**Errors:**
- `IdentityFactoryNotSet`: Identity factory not configured
- `UserAlreadyRegistered`: User already has an identity
- `IdentityCreationFailed`: Factory call failed
- `InvalidIdentityContract`: Deployed address invalid

**Example (cast):**
```bash
cast send $DIAMOND_ADDRESS "registerUser()" \
  --private-key $USER_PRIVATE_KEY \
  --rpc-url $SEPOLIA_RPC_URL
```

---

#### `GET getIdentityStatus(address)`

**Description:** Retrieves comprehensive identity status including KYC/KYB verification.

**Request:**
```solidity
function getIdentityStatus(address user) external view returns (
    address identityContract,
    bool hasKYB,
    uint64 kybExpiry,
    address kybIssuer,
    bool hasKYC,
    uint64 kycExpiry,
    address kycIssuer,
    bool isVerified,
    uint64 linkedAt
)
```

**Response:**
```json
{
  "identityContract": "0x1234...5678",
  "hasKYB": true,
  "kybExpiry": 1735689600,
  "kybIssuer": "0xABCD...EF00",
  "hasKYC": true,
  "kycExpiry": 1735689600,
  "kycIssuer": "0xABCD...EF00",
  "isVerified": false,
  "linkedAt": 1672531200
}
```

**Example:**
```bash
cast call $DIAMOND_ADDRESS "getIdentityStatus(address)" $USER_ADDRESS \
  --rpc-url $SEPOLIA_RPC_URL
```

---

#### `GET isKYBVerified(address)`

**Description:** Checks if a user has valid KYB (Know Your Business) verification.

**Request:**
```solidity
function isKYBVerified(address user) external view returns (
    bool hasKYB,
    uint64 expiry,
    address issuer
)
```

**Response:**
```json
{
  "hasKYB": true,
  "expiry": 1735689600,
  "issuer": "0xABCD...EF00"
}
```

**Use Case:** Called by factory before allowing campaign creation.

---

#### `GET isKYCVerified(address)`

**Description:** Checks if a user has valid KYC (Know Your Customer) verification.

**Request:**
```solidity
function isKYCVerified(address user) external view returns (
    bool hasKYC,
    uint64 expiry,
    address issuer
)
```

**Response:**
```json
{
  "hasKYC": true,
  "expiry": 1735689600,
  "issuer": "0xABCD...EF00"
}
```

**Use Case:** Called before accepting donations.

---

### Campaign Creation

#### `POST createNewCampaign(...)`

**Description:** Deploys a new campaign instance for a KYB-verified user.

**Request:**
```solidity
function createNewCampaign(
    string calldata title,
    string calldata description,
    uint256 goalAmount,
    address token,
    uint64 duration
) external returns (
    address campaignAddress,
    uint256 campaignId
)
```

**Parameters:**
| Parameter | Type | Description | Example |
|-----------|------|-------------|---------|
| `title` | string | Campaign title (max 200 chars) | "Clean Water for Rural Africa" |
| `description` | string | Detailed description | "This project aims to..." |
| `goalAmount` | uint256 | Funding goal in token units | `1000000000000000000000` (1000 ETH) |
| `token` | address | ERC20 token or `address(0)` for ETH | `0x0000...0000` or `0x779877...` |
| `duration` | uint64 | Campaign duration in seconds | `2592000` (30 days) |

**Response:**
```json
{
  "campaignAddress": "0x5678...1234",
  "campaignId": 42
}
```

**Events Emitted:**
```solidity
event CampaignRegistered(
    uint256 indexed campaignId,
    address indexed campaignAddress,
    address indexed creator
)

event CampaignInitialized(
    address indexed creator,
    string title,
    uint256 goalAmount,
    uint64 deadline
)
```

**Errors:**
- `Factory_NotKYBVerified`: Creator lacks KYB verification
- `Factory_NoIdentityContract`: Creator has no identity
- `Factory_KYBExpired`: KYB verification expired
- `Factory_ZeroGoal`: Goal amount is zero
- `Factory_InvalidDuration`: Duration < 1 day (86400 seconds)
- `Factory_InvalidTitle`: Title is empty
- `Factory_ImplementationNotSet`: Campaign logic not set by admin
- `Factory_ProxyDeploymentFailed`: Minimal proxy deployment failed
- `Factory_InitializationFailed`: Campaign initialization failed

**Example:**
```bash
cast send $DIAMOND_ADDRESS "createNewCampaign(string,string,uint256,address,uint64)" \
  "Solar Farm Initiative" \
  "Building 100MW solar farm in Sub-Saharan Africa" \
  "1000000000000000000000" \
  "0x0000000000000000000000000000000000000000" \
  "2592000" \
  --private-key $CREATOR_PRIVATE_KEY \
  --rpc-url $SEPOLIA_RPC_URL
```

---

### Campaign Interactions

#### `POST donate(uint256)`

**Description:** Donates to a campaign (called on CampaignInstance, not Diamond).

**Request:**
```solidity
function donate(uint256 amount) external payable
```

**Parameters:**
| Parameter | Type | Description | Notes |
|-----------|------|-------------|-------|
| `amount` | uint256 | Donation amount | Must match `msg.value` for native token |

**Response:**
```solidity
// No return value - check events
```

**Events Emitted:**
```solidity
event DonationReceived(
    address indexed donor,
    uint256 amount,
    uint256 newTotalRaised
)

event DonorRegistered(
    address indexed donor,
    address indexed identity,
    uint256 totalDonations
)

event VotingPowerUpdated(
    address indexed donor,
    uint256 oldPower,
    uint256 newPower
)
```

**Errors:**
- `CampaignInstance_NotInitialized`: Campaign not initialized
- `CampaignInstance_CampaignNotActive`: Campaign not active
- `CampaignInstance_CampaignEnded`: Deadline passed
- `CampaignInstance_InvalidAmount`: Amount is zero
- `CampaignInstance_NotKYCVerified`: Donor lacks KYC
- `CampaignInstance_DonationExceedsMaximum`: Exceeds max limit
- `CampaignInstance_DonationBelowMinimum`: Below min limit
- `CampaignInstance_NativeTokenMismatch`: `msg.value` ≠ `amount`
- `CampaignInstance_NoNativeTokensExpected`: Sent ETH to ERC20 campaign

**Example (Native ETH):**
```bash
cast send $CAMPAIGN_ADDRESS "donate(uint256)" \
  "1000000000000000000" \
  --value 1ether \
  --private-key $DONOR_PRIVATE_KEY \
  --rpc-url $SEPOLIA_RPC_URL
```

**Example (ERC20):**
```bash
# 1. Approve campaign to spend tokens
cast send $TOKEN_ADDRESS "approve(address,uint256)" \
  $CAMPAIGN_ADDRESS \
  "10000000000000000000" \
  --private-key $DONOR_PRIVATE_KEY

# 2. Donate tokens
cast send $CAMPAIGN_ADDRESS "donate(uint256)" \
  "10000000000000000000" \
  --private-key $DONOR_PRIVATE_KEY \
  --rpc-url $SEPOLIA_RPC_URL
```

---

#### `POST createMilestone(...)`

**Description:** Creates a new milestone for a campaign (creator only).

**Request:**
```solidity
function createMilestone(
    string calldata milestoneTitle,
    string calldata milestoneDescription,
    uint32 percentage,
    uint64 deadline,
    MilestoneType mType
) external returns (uint32 milestoneId)
```

**Parameters:**
| Parameter | Type | Description | Example |
|-----------|------|-------------|---------|
| `milestoneTitle` | string | Milestone title | "Phase 1: Solar Panel Installation" |
| `milestoneDescription` | string | Detailed description | "Install 500 solar panels..." |
| `percentage` | uint32 | % of goal (basis points) | `2500` (25.00%) |
| `deadline` | uint64 | Completion deadline (Unix) | `1735689600` |
| `mType` | enum | Milestone type | `0` (FUNDING_PROPOSAL) |

**Milestone Types:**
```solidity
enum MilestoneType {
    FUNDING_PROPOSAL,    // 0: Initial funding request
    WORK_DELIVERY,       // 1: Evidence of completed work
    FINANCIAL_REPORT,    // 2: Spending transparency
    IMPACT_MEASUREMENT   // 3: Social/environmental impact
}
```

**Response:**
```json
{
  "milestoneId": 1
}
```

**Events Emitted:**
```solidity
event MilestoneCreated(
    uint32 indexed milestoneId,
    string title,
    uint32 percentage,
    uint64 deadline
)
```

**Errors:**
- `CampaignInstance_NotInitialized`: Campaign not initialized
- `CampaignInstance_NotCreator`: Caller not campaign creator
- `CampaignInstance_CampaignNotActive`: Campaign not active
- `CampaignInstance_InvalidPercentage`: Percentage = 0 or > 10000
- `CampaignInstance_CampaignEnded`: Deadline in the past

**Example:**
```bash
cast send $CAMPAIGN_ADDRESS "createMilestone(string,string,uint32,uint64,uint8)" \
  "Phase 1: Land Acquisition" \
  "Secure 100 hectares of land for solar farm" \
  "2500" \
  "1735689600" \
  "0" \
  --private-key $CREATOR_PRIVATE_KEY \
  --rpc-url $SEPOLIA_RPC_URL
```

---

#### `POST submitEvidence(...)`

**Description:** Submits evidence for milestone completion (triggers oracle verification).

**Request:**
```solidity
function submitEvidence(
    uint32 milestoneId,
    string calldata evidenceURI
) external
```

**Parameters:**
| Parameter | Type | Description | Example |
|-----------|------|-------------|---------|
| `milestoneId` | uint32 | Milestone ID | `1` |
| `evidenceURI` | string | IPFS/Arweave link | `ipfs://QmX...abc` |

**Events Emitted:**
```solidity
event EvidenceSubmitted(
    uint32 indexed milestoneId,
    string evidenceURI,
    uint64 timestamp
)

event OracleVerificationRequested(
    uint256 indexed campaignId,
    uint32 indexed milestoneId,
    address indexed oracle,
    bytes32 requestId
)
```

**Errors:**
- `CampaignInstance_NotInitialized`: Campaign not initialized
- `CampaignInstance_NotCreator`: Caller not creator
- `CampaignInstance_CampaignNotActive`: Campaign not active
- `CampaignInstance_MilestoneNotFound`: Invalid milestone ID
- `CampaignInstance_InvalidMilestoneStatus`: Milestone already processed

**Example:**
```bash
cast send $CAMPAIGN_ADDRESS "submitEvidence(uint32,string)" \
  "1" \
  "ipfs://QmXa1b2c3d4e5f6g7h8i9j0k..." \
  --private-key $CREATOR_PRIVATE_KEY \
  --rpc-url $SEPOLIA_RPC_URL
```

---

#### `POST finalizeCampaign()`

**Description:** Finalizes campaign after deadline (anyone can call, typically Chainlink Automation).

**Request:**
```solidity
function finalizeCampaign() external
```

**Response:**
```solidity
// No return value - check events
```

**Events Emitted:**
```solidity
event CampaignStateUpdated(
    CampaignState oldState,
    CampaignState newState
)

event CampaignSuccessful(
    uint256 totalRaised,
    uint256 goalAmount
)
// OR
event CampaignFailed(
    uint256 totalRaised,
    uint256 goalAmount
)
```

**Logic:**
- If `totalRaised >= goalAmount` → `CampaignState.Successful`
- If `totalRaised < goalAmount` → `CampaignState.Failed` (refunds enabled)

**Errors:**
- `CampaignInstance_NotInitialized`: Campaign not initialized
- `CampaignInstance_DeadlineNotReached`: Deadline not yet passed
- `CampaignInstance_AlreadyFinalized`: Campaign already finalized

**Example:**
```bash
cast send $CAMPAIGN_ADDRESS "finalizeCampaign()" \
  --rpc-url $SEPOLIA_RPC_URL
```

---

#### `POST claimRefund()`

**Description:** Claims refund if campaign failed (pull payment pattern).

**Request:**
```solidity
function claimRefund() external
```

**Response:**
```solidity
// No return value - check events
```

**Events Emitted:**
```solidity
event RefundClaimed(
    address indexed donor,
    uint256 amount
)
```

**Errors:**
- `CampaignInstance_NotInitialized`: Campaign not initialized
- `CampaignInstance_RefundNotAvailable`: Campaign not in Failed state
- `CampaignInstance_NoContribution`: Caller has no contribution

**Example:**
```bash
cast send $CAMPAIGN_ADDRESS "claimRefund()" \
  --private-key $DONOR_PRIVATE_KEY \
  --rpc-url $SEPOLIA_RPC_URL
```

---

#### `POST batchRefund(address[])`

**Description:** Batch refunds multiple donors (creator only, gas optimization).

**Request:**
```solidity
function batchRefund(address[] calldata recipients) external
```

**Parameters:**
| Parameter | Type | Description | Example |
|-----------|------|-------------|---------|
| `recipients` | address[] | Array of donor addresses | `[0xAlice, 0xBob, 0xCharlie]` |

**Response:**
```solidity
// No return value - check events per recipient
```

**Events Emitted:**
```solidity
event RefundClaimed(
    address indexed donor,
    uint256 amount
)
// Emitted once per successful refund
```

**Errors:**
- `CampaignInstance_NotInitialized`: Campaign not initialized
- `CampaignInstance_NotCreator`: Caller not creator
- `CampaignInstance_RefundNotAvailable`: Campaign not Failed

**Example:**
```bash
cast send $CAMPAIGN_ADDRESS "batchRefund(address[])" \
  "[0x1111...,0x2222...,0x3333...]" \
  --private-key $CREATOR_PRIVATE_KEY \
  --rpc-url $SEPOLIA_RPC_URL
```

---

### DAO Voting

#### `POST submitVote(...)`

**Description:** Submits a vote for milestone approval (DAO members only).

**Request:**
```solidity
function submitVote(
    uint256 campaignId,
    uint32 milestoneId,
    bool approve
) external
```

**Parameters:**
| Parameter | Type | Description | Example |
|-----------|------|-------------|---------|
| `campaignId` | uint256 | Campaign ID | `42` |
| `milestoneId` | uint32 | Milestone ID | `1` |
| `approve` | bool | Approve or reject | `true` |

**Response:**
```solidity
// No return value - check events
```

**Events Emitted:**
```solidity
event DAOVoteRegistered(
    uint256 indexed campaignId,
    uint32 indexed milestoneId,
    address indexed voter,
    uint256 votingPower,
    bool approved
)
```

**Voting Power Calculation:**
```solidity
votingPower = totalDonations[voter]  // Proportional to all donations
```

**Errors:**
- `Coordinator_NoIdentityContract`: Voter has no identity
- `Coordinator_NotKYBVerified`: Voter not KYB verified
- `Coordinator_KYBExpired`: Voter's KYB expired
- `Coordinator_CampaignNotFound`: Invalid campaign ID
- `Coordinator_CampaignNotActive`: Campaign not active
- `Coordinator_AlreadyVoted`: Voter already voted on this milestone

**Example:**
```bash
cast send $DIAMOND_ADDRESS "submitVote(uint256,uint32,bool)" \
  "42" \
  "1" \
  "true" \
  --private-key $DONOR_PRIVATE_KEY \
  --rpc-url $SEPOLIA_RPC_URL
```

---

#### `POST aggregateVotes(...)`

**Description:** Aggregates votes and submits result to campaign (governance only).

**Request:**
```solidity
function aggregateVotes(
    uint256 campaignId,
    uint32 milestoneId
) external
```

**Response:**
```solidity
// No return value - check events
```

**Events Emitted:**
```solidity
event DAOVoteAggregated(
    uint256 indexed campaignId,
    uint32 indexed milestoneId,
    uint256 totalApproval,
    uint256 totalVotes,
    bool approved
)
```

**Approval Logic:**
```solidity
approvalPercentage = (approvalVotes * 10000) / totalVotes
approved = approvalPercentage > 5000  // > 50%
```

**Errors:**
- `Coordinator_NotGovernance`: Caller not governance address
- `Coordinator_VotingNotComplete`: No votes submitted

**Example:**
```bash
cast send $DIAMOND_ADDRESS "aggregateVotes(uint256,uint32)" \
  "42" \
  "1" \
  --private-key $GOVERNANCE_PRIVATE_KEY \
  --rpc-url $SEPOLIA_RPC_URL
```

---

### View Functions

#### `GET getVotingPower(address)`

**Description:** Returns donor's total voting power across all campaigns.

**Request:**
```solidity
function getVotingPower(address donor) external view returns (uint256)
```

**Response:**
```json
{
  "votingPower": "5000000000000000000000"
}
```

**Example:**
```bash
cast call $DIAMOND_ADDRESS "getVotingPower(address)" $DONOR_ADDRESS \
  --rpc-url $SEPOLIA_RPC_URL
```

---

#### `GET getTotalDonations(address)`

**Description:** Returns donor's total donations across all campaigns.

**Request:**
```solidity
function getTotalDonations(address donor) external view returns (uint256)
```

**Response:**
```json
{
  "totalDonations": "5000000000000000000000"
}
```

---

#### `GET getDonorTier(address)`

**Description:** Returns donor's community tier.

**Request:**
```solidity
function getDonorTier(address donor) external view returns (uint32)
```

**Response:**
```json
{
  "tier": 3
}
```

**Tier Levels:**
| Tier | Name | Total Donations | Benefits |
|------|------|-----------------|----------|
| 0 | None | < 10 ETH | Basic access |
| 1 | Bronze | ≥ 10 ETH | Priority support |
| 2 | Silver | ≥ 100 ETH | Exclusive events |
| 3 | Gold | ≥ 1,000 ETH | Governance role |
| 4 | Platinum | ≥ 10,000 ETH | Advisory board |

---

#### `GET getCampaignAddress(uint256)`

**Description:** Returns campaign address by ID.

**Request:**
```solidity
function getCampaignAddress(uint256 campaignId) external view returns (address)
```

**Response:**
```json
{
  "campaignAddress": "0x5678...1234"
}
```

---

## 💡 Usage Examples

### Complete Campaign Lifecycle

```bash
#!/bin/bash

# Configuration
DIAMOND="0xYourDiamondAddress"
CREATOR_KEY="0xCreatorPrivateKey"
DONOR_KEY="0xDonorPrivateKey"
RPC="$SEPOLIA_RPC_URL"

# ========================================
# Step 1: Register Creator Identity
# ========================================
echo "Registering creator identity..."
cast send $DIAMOND "registerUser()" \
  --private-key $CREATOR_KEY \
  --rpc-url $RPC

# ========================================
# Step 2: Admin Verifies KYB (Off-chain)
# ========================================
# Trusted issuer adds KYB claim to creator's identity contract
# (This happens off-chain via the claim issuer's interface)

# ========================================
# Step 3: Create Campaign
# ========================================
echo "Creating campaign..."
CAMPAIGN_TX=$(cast send $DIAMOND "createNewCampaign(string,string,uint256,address,uint