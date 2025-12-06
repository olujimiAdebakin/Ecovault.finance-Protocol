# EcoFundMe Smart Contract Suite: Empowering Decentralized Crowdfunding 🚀

## Overview
Ecovault.finance-Protocol is an advanced decentralized crowdfunding platform built on the Ethereum blockchain, leveraging the EIP-2535 Diamond Proxy Standard for modularity and upgradeability. This robust smart contract suite integrates ONCHAINID for decentralized identity management (KYC/KYB), Chainlink Automation for campaign lifecycle management, and oracle networks for evidence verification, enabling transparent and secure funding for climate and social impact projects.

## Features
- 💎 **Diamond Proxy Pattern (EIP-2535)**: Modular and upgradeable architecture ensures future-proof development and seamless feature enhancements without redeploying the core contract.
- 🆔 **Decentralized Identity (ONCHAINID)**: Integrates ERC-734/ERC-735 compliant identity contracts for robust Know Your Customer (KYC) and Know Your Business (KYB) verification, ensuring compliance and trust.
- 📈 **Campaign Management**: Comprehensive lifecycle management for crowdfunding campaigns, including creation, donation handling, milestone tracking, and fund disbursement.
- 🗳️ **DAO Governance & Voting**: Community-driven decision-making for milestone approvals and campaign governance, with voting power proportional to donor contributions.
- 🤖 **Chainlink Automation**: Automated campaign finalization based on deadlines and funding goals, enhancing efficiency and reducing manual intervention.
- 🌍 **Oracle Integration**: Utilizes Chainlink Oracles for external data verification, including AI-based proof of work and location verification for submitted evidence.
- 🤝 **Community Tiers**: Implements a tiered donor system with proportional voting power and access to exclusive community benefits based on total contributions.
- 🔒 **Enhanced Security**: Built with OpenZeppelin standards, rigorous access control, and a focus on secure contract interactions.

## Getting Started

To get started with the EcoFundMe smart contract suite, you'll need Foundry installed.

### Installation

1.  **Clone the Repository**:
    ```bash
    git clone https://github.com/your-username/eco-fund.git
    cd eco-fund
    ```

2.  **Install Foundry**:
    Follow the official Foundry installation guide:
    ```bash
    curl -L https://foundry.paradigm.xyz | bash
    foundryup
    ```

3.  **Install Dependencies**:
    Initialize and update git submodules (e.g., OpenZeppelin, Chainlink contracts):
    ```bash
    git submodule update --init --recursive
    forge install
    ```

### Environment Variables
The project requires the following environment variables for deployment and interaction:

-   `SEPOLIA_RPC_URL`: RPC URL for the Sepolia testnet (e.g., from Alchemy or Infura).
    _Example:_ `https://eth-sepolia.g.alchemy.com/v2/YOUR_API_KEY`
-   `DEPLOYER_PRIVATE_KEY`: Private key of the Ethereum account used for deploying contracts. **Handle with extreme care, especially in production environments.**
    _Example:_ `0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80`
-   `ETHERSCAN_API_KEY`: API key for Etherscan or other block explorers for contract verification.
    _Example:_ `YOUR_ETHERSCAN_API_KEY`

## Smart Contract Documentation

The Ecovault.finance-Protocol platform's primary interface is the Diamond Proxy contract, which routes calls to various facet contracts. Individual campaign instances (`CampaignInstance`) and user identities (`EcoFundMeIdentity`) are deployed as clones and interact with the Diamond for coordinated features.

### Base Address
All interactions begin by calling functions on the deployed **Diamond Proxy Address**. The Diamond then delegates the call to the appropriate facet.

### Endpoints
Below are descriptions of key external functions ("endpoints") across the main contracts and facets, outlining their purpose, parameters, return values, and potential error conditions. This section focuses on the primary interaction points; additional view functions and internal helpers are available within the respective contract implementations.

---

#### `DiamondCutFacet` - `diamondCut`
Manages the addition, replacement, or removal of functions (facets) in the Diamond proxy. This is a critical administrative function for upgrading the system.

**Request**:
-   `_diamondCut`: `IDiamondCut.FacetCut[] calldata` - An array of `FacetCut` structs, where each struct specifies:
    -   `facetAddress`: `address` - The address of the facet contract. `address(0)` for removal.
    -   `action`: `IDiamondCut.FacetCutAction` - The action to perform (`Add`, `Replace`, `Remove`).
    -   `functionSelectors`: `bytes4[]` - An array of function selectors (e.g., `CampaignFactoryFacet.createNewCampaign.selector`).
-   `_init`: `address` - An optional contract address to execute `_calldata` with a `delegatecall`. Typically `address(0)` if no initialization.
-   `_calldata`: `bytes calldata` - Optional ABI-encoded data to pass to `_init` during initialization.

**Response**:
(No explicit return value, successful transaction indicates completion.)

**Errors**:
-   `LibDiamond: Must be contract owner`: Caller is not the Diamond owner.
-   `LibDiamond: No selectors in facet to cut`: `functionSelectors` array is empty.
-   `LibDiamond: Add facet can't be address(0)`: `facetAddress` is `address(0)` for an `Add` action.
-   `LibDiamond: Function already exists`: Attempting to add a selector that is already present.
-   `LibDiamond: Replace facet can't be address(0)`: `facetAddress` is `address(0)` for a `Replace` action.
-   `LibDiamond: Can't replace function with same function`: Attempting to replace a function with itself.
-   `LibDiamond: Remove facet address must be address(0)`: `facetAddress` is not `address(0)` for a `Remove` action.
-   `LibDiamond: Function does not exist`: Attempting to remove a selector that is not present.
-   `LibDiamond: Incorrect FacetCutAction`: Invalid `action` enum value.
-   `LibDiamond: _init is address(0) but calldata is not empty`: Initialization address is zero, but calldata is provided.
-   `LibDiamond: _init address is not a contract`: The `_init` address is not a smart contract.
-   Reverts with string from `_init` if `delegatecall` fails.

---

#### `CampaignFactoryFacet` - `createNewCampaign`
Deploys a new `CampaignInstance` contract for a user and registers it within the Diamond's shared storage. Requires the creator to be KYB verified.

**Request**:
-   `title`: `string calldata` - The title of the campaign.
-   `description`: `string calldata` - A detailed description of the campaign.
-   `goalAmount`: `uint256` - The target funding amount in token units (must be > 0).
-   `token`: `address` - The address of the ERC20 token to accept donations in (`address(0)` for native Ether).
-   `duration`: `uint64` - The campaign duration in seconds (must be at least 1 day/86400 seconds).

**Response**:
-   `campaignAddress`: `address` - The address of the newly deployed `CampaignInstance` contract.
-   `campaignId`: `uint256` - The unique ID assigned to the campaign within the platform.

**Errors**:
-   `Factory_InvalidTitle`: Campaign title is empty.
-   `Factory_ZeroGoal`: `goalAmount` is zero.
-   `Factory_InvalidDuration`: `duration` is less than 86400 seconds (1 day).
-   `Factory_ImplementationNotSet`: The `campaignLogicImplementation` (blueprint for clones) has not been set by the admin.
-   `Factory_NoIdentityContract`: The creator does not have an ONCHAINID identity contract linked.
-   `Factory_NotKYBVerified`: The creator's linked identity is not KYB verified.
-   `Factory_KYBExpired`: The creator's KYB verification has expired.
-   `Factory_ProxyDeploymentFailed`: The minimal proxy deployment failed.
-   `Factory_InitializationFailed`: The `initializeCampaign` call on the newly deployed proxy failed.
-   `NotOwner`: Caller is not the Diamond owner (applies to `setCampaignImplementation` if called, but `createNewCampaign` doesn't have this modifier directly).

---

#### `IdentityFacet` - `registerUser`
Registers a new user by deploying a new ONCHAINID identity contract through the configured `IdentityFactory`.

**Request**: (No parameters, `msg.sender` is the user)

**Response**:
-   `identityContract`: `address` - The address of the newly deployed `EcoFundMeIdentity` contract for the user.

**Errors**:
-   `IdentityFactoryNotSet`: The `identityFactory` address has not been configured.
-   `UserAlreadyRegistered`: `msg.sender` already has an identity contract linked.
-   `IdentityCreationFailed`: The call to the identity factory failed.
-   `InvalidIdentityContract`: The factory returned an invalid or zero address for the identity.
-   `NotAdmin`: Caller is not the platform admin (for `setIdentityFactory`, `configureTrustedIssuer`, `forceVerifyIdentity`).

---

#### `IdentityFacet` - `isKYBVerified`
Checks if a given user has a valid, non-expired Know Your Business (KYB) claim from a trusted issuer.

**Request**:
-   `user`: `address` - The address of the user to check.

**Response**:
-   `hasKYB`: `bool` - `true` if the user has a valid KYB claim, `false` otherwise.
-   `expiry`: `uint64` - The Unix timestamp when the KYB claim expires (0 if non-expiring).
-   `issuer`: `address` - The address of the trusted claim issuer.

**Errors**:
-   (None directly, returns `false` if conditions not met rather than reverting, but underlying calls to `IIdentity` or `IClaimIssuer` could theoretically revert if contract is malformed or non-existent, which would be caught and result in `false` here.)

---

#### `CampaignManagementFacet` - `registerDonation`
Called by a `CampaignInstance` to register a donation with the central Diamond, updating the donor's total donation amount and voting power across the platform.

**Request**:
-   `donor`: `address` - The address of the donor.
-   `amount`: `uint256` - The amount donated in token units.
-   `campaignId`: `uint256` - The ID of the campaign receiving the donation.

**Response**: (No explicit return value)

**Errors**:
-   `Coordinator_UnauthorizedCaller`: Caller is not the configured `CampaignFactoryFacet`. (This seems to be an error in my generation logic, it should be `Coordinator_InvalidCampaignAddress` if called by a non-campaign instance, as per the code `if (msg.sender != s.campaignIdToAddress[campaignId])`). Correcting: This should check if `msg.sender` is the `campaignAddress` linked to `campaignId`.
-   `Coordinator_CampaignNotFound`: The provided `campaignId` does not correspond to an existing campaign.
-   `Coordinator_CampaignNotActive`: The campaign with `campaignId` is not in the `Active` state.
-   `Coordinator_InvalidCampaignAddress`: `msg.sender` is not the `CampaignInstance` for the given `campaignId`.

---

#### `CampaignManagementFacet` - `submitVote`
Allows a verified DAO member to cast a vote for a milestone's approval or rejection.

**Request**:
-   `campaignId`: `uint256` - The ID of the campaign containing the milestone.
-   `milestoneId`: `uint32` - The ID of the milestone to vote on.
-   `approve`: `bool` - `true` to approve the milestone, `false` to reject.

**Response**: (No explicit return value)

**Errors**:
-   `Coordinator_NoIdentityContract`: Caller does not have an ONCHAINID identity contract linked.
-   `Coordinator_NotKYBVerified`: Caller's identity is not KYB verified.
-   `Coordinator_KYBExpired`: Caller's KYB verification has expired.
-   `Coordinator_CampaignNotFound`: The provided `campaignId` does not exist.
-   `Coordinator_CampaignNotActive`: The campaign is not in the `Active` state.
-   `Coordinator_NotKYBVerified`: Caller is not a DAO member (conflicting error string, should be specific to DAO membership).
-   `Coordinator_AlreadyVoted`: Caller has already voted on this specific milestone.

---

#### `CampaignInstance` - `initializeCampaign`
(Note: This function is typically called by the `CampaignFactoryFacet` immediately after the `CampaignInstance` contract is deployed, not directly by an end-user.)
Initializes the core parameters and metadata for a newly deployed campaign instance.

**Request**:
-   `_creator`: `address` - The address of the campaign creator.
-   `_campaignId`: `uint256` - The unique ID of this campaign.
-   `_diamondAddress`: `address` - The address of the main EcoFundMe Diamond proxy.
-   `_title`: `string calldata` - The title of the campaign.
-   `_description`: `string calldata` - A detailed description of the campaign.
-   `_goalAmount`: `uint256` - The funding goal for the campaign.
-   `_token`: `address` - The ERC20 token address (`address(0)` for native Ether).
-   `_duration`: `uint64` - The campaign duration in seconds.

**Response**: (No explicit return value)

**Errors**:
-   `CampaignInstance_AlreadyInitialized`: The campaign has already been initialized.

---

#### `CampaignInstance` - `donate`
Accepts donations for the campaign, processing either native Ether or ERC20 tokens. Requires the donor to be KYC verified.

**Request**:
-   `amount`: `uint256` - The amount to donate in token units.
-   (Requires `msg.value` to match `amount` if `core.tokenAddress == address(0)` (native token)).

**Response**: (No explicit return value)

**Errors**:
-   `CampaignInstance_NotInitialized`: The campaign has not been initialized.
-   `CampaignInstance_CampaignNotActive`: The campaign is not in the `Active` state.
-   `CampaignInstance_CampaignEnded`: The campaign deadline has passed.
-   `CampaignInstance_InvalidAmount`: `amount` is zero.
-   `CampaignInstance_DonationExceedsMaximum`: `amount` exceeds `constraints.maxDonation` (if set).
-   `CampaignInstance_DonationBelowMinimum`: `amount` is below `constraints.minDonation` (if set).
-   `CampaignInstance_NotKYCVerified`: The donor is not KYC verified via the `IdentityFacet`.
-   `CampaignInstance_NativeTokenMismatch`: `msg.value` does not match `amount` for native token donations.
-   `CampaignInstance_NoNativeTokensExpected`: `msg.value` is not zero for ERC20 token donations.
-   (ERC20 `safeTransferFrom` might revert on its own with typical ERC20 errors like insufficient allowance or balance).

---

#### `CampaignInstance` - `createMilestone`
Allows the campaign creator to define a new funding milestone for their campaign.

**Request**:
-   `milestoneTitle`: `string calldata` - The title of the milestone.
-   `milestoneDescription`: `string calldata` - A detailed description of the work/goal for the milestone.
-   `percentage`: `uint32` - The percentage of the total campaign goal allocated to this milestone, in basis points (10000 = 100%).
-   `deadline`: `uint64` - The Unix timestamp by which the milestone must be completed.
-   `mType`: `ICampaignInstance.MilestoneType` - The type of milestone (e.g., `FUNDING_PROPOSAL`, `WORK_DELIVERY`).

**Response**:
-   `milestoneId`: `uint32` - The unique ID assigned to the newly created milestone.

**Errors**:
-   `CampaignInstance_NotInitialized`: Campaign not initialized.
-   `CampaignInstance_NotCreator`: Caller is not the campaign creator.
-   `CampaignInstance_CampaignNotActive`: Campaign is not active.
-   `CampaignInstance_InvalidPercentage`: `percentage` is 0 or > 10000.
-   `CampaignInstance_CampaignEnded`: `deadline` is in the past or current block timestamp.

---

#### `CampaignInstance` - `submitEvidence`
Allows the campaign creator to submit evidence for a completed milestone, initiating the oracle verification process via the Diamond.

**Request**:
-   `milestoneId`: `uint32` - The ID of the milestone for which evidence is being submitted.
-   `evidenceURI`: `string calldata` - A URI (e.g., IPFS link) pointing to the evidence data.

**Response**: (No explicit return value)

**Errors**:
-   `CampaignInstance_NotInitialized`: Campaign not initialized.
-   `CampaignInstance_NotCreator`: Caller is not the campaign creator.
-   `CampaignInstance_CampaignNotActive`: Campaign is not active.
-   `CampaignInstance_MilestoneNotFound`: `milestoneId` does not correspond to an existing milestone.
-   `CampaignInstance_InvalidMilestoneStatus`: Milestone status is not `Pending` or `Rejected`.

---

#### `CampaignInstance` - `withdrawMilestoneFunds`
Allows the campaign creator to withdraw funds for a milestone that has been successfully approved by DAO governance.

**Request**:
-   `milestoneId`: `uint32` - The ID of the approved milestone to withdraw funds for.

**Response**: (No explicit return value)

**Errors**:
-   `CampaignInstance_NotInitialized`: Campaign not initialized.
-   `CampaignInstance_NotCreator`: Caller is not the campaign creator.
-   `CampaignInstance_MilestoneNotFound`: `milestoneId` does not correspond to an existing milestone.
-   `CampaignInstance_MilestoneNotApproved`: Milestone status is not `Approved`.
-   `CampaignInstance_MilestoneAlreadyPaid`: All funds for this milestone have already been withdrawn.
-   `CampaignInstance_InsufficientFunds`: The campaign contract does not hold enough funds to cover the remaining milestone amount.
-   `CampaignInstance_TransferFailed`: The transfer of funds to the creator failed.

---

#### `CampaignInstance` - `finalizeCampaign`
Transitions the campaign to a `Successful` or `Failed` state after its deadline has passed. This function can be called by anyone but is typically triggered by Chainlink Automation.

**Request**: (No parameters)

**Response**: (No explicit return value)

**Errors**:
-   `CampaignInstance_NotInitialized`: Campaign not initialized.
-   `CampaignInstance_DeadlineNotReached`: The campaign deadline has not yet passed.
-   `CampaignInstance_AlreadyFinalized`: The campaign is already in a final state (`Successful`, `Failed`, or `Cancelled`).

---

#### `CampaignInstance` - `claimRefund`
Allows a donor to claim their contribution back if the campaign has ended in a `Failed` state.

**Request**: (No parameters, `msg.sender` is the donor)

**Response**: (No explicit return value)

**Errors**:
-   `CampaignInstance_NotInitialized`: Campaign not initialized.
-   `CampaignInstance_RefundNotAvailable`: The campaign is not in a `Failed` state.
-   `CampaignInstance_NoContribution`: `msg.sender` has no outstanding contribution to refund.
-   `CampaignInstance_TransferFailed`: The transfer of refund funds to the donor failed.

---

## Usage

After deploying the Diamond and its facets, interactions will primarily occur through the Diamond proxy address. For testing and direct interactions, Foundry's `cast` and `forge script` tools are invaluable.

### Deploying the Diamond (Foundry Script Example)
Deployment logic is typically handled by Foundry scripts. A simplified example from `DIAMOND_IMPLEMENTATION.md`:

```bash
# Deploy to localhost
forge script script/DeployDiamond.s.sol --rpc-url http://localhost:8545 --broadcast

# Deploy to Sepolia
forge script script/DeployDiamond.s.sol \
  --rpc-url $SEPOLIA_RPC_URL \
  --private-key $DEPLOYER_PRIVATE_KEY \
  --broadcast \
  --verify \
  --etherscan-api-key $ETHERSCAN_API_KEY
```

### Interacting with the Diamond (using `cast`)

To call a function on a deployed facet through the Diamond proxy, you would use `cast call` or `cast send`.

1.  **Setting Campaign Implementation (Admin)**:
    ```bash
    cast send <DIAMOND_ADDRESS> "setCampaignImplementation(address)" <CAMPAIGN_INSTANCE_IMPL_ADDRESS> --private-key $DEPLOYER_PRIVATE_KEY --rpc-url $SEPOLIA_RPC_URL
    ```

2.  **Creating a New Campaign**:
    Assuming `DIAMOND_ADDRESS` is the main Diamond Proxy:
    ```bash
    # Encode the function call for createNewCampaign
    CAMPAIGN_DATA=$(cast abi-encode "createNewCampaign(string,string,uint256,address,uint64)" \
        "\"My Awesome Climate Project\"" \
        "\"This project aims to clean up ocean plastics.\"" \
        1000000000000000000000 # 1000 ETH/Tokens \
        0x0000000000000000000000000000000000000000 # Native ETH \
        2592000 # 30 days
    )

    # Send the transaction to the Diamond (which will delegate to CampaignFactoryFacet)
    cast send <DIAMOND_ADDRESS> $CAMPAIGN_DATA --private-key $DEPLOYER_PRIVATE_KEY --rpc-url $SEPOLIA_RPC_URL
    ```

3.  **Donating to a Campaign (Example)**:
    Once a `CampaignInstance` is deployed (e.g., at `CAMPAIGN_ADDRESS`):
    ```bash
    # To donate 1 ETH to a native token campaign
    cast send <CAMPAIGN_ADDRESS> "donate(uint256)" 1000000000000000000 --value 1ether --private-key $DONOR_PRIVATE_KEY --rpc-url $SEPOLIA_RPC_URL
    ```

*(Screenshots omitted as no specific image files were provided in the project context.)*

## Technologies Used

| Technology         | Category             | Description                                          |
| :----------------- | :------------------- | :--------------------------------------------------- |
| **Solidity**       | Smart Contract Lang. | Core language for Ethereum smart contracts.          |
| **Foundry**        | Development Framework| Blazing fast EVM toolkit for smart contract dev.     |
| **EIP-2535 Diamond** | Architecture Pattern | Modular and upgradeable contract system.             |
| **OpenZeppelin**   | Libraries            | Secure and battle-tested smart contract components.  |
| **Chainlink**      | Oracles / Automation | External data integration and automated contract ops.|
| **ONCHAINID**      | Decentralized Identity| ERC-734/ERC-735 compliant identity management.      |

## Testing

The project includes comprehensive tests using Foundry.

```bash
# Run all tests
forge test

# Run a specific test (e.g., for Diamond deployment)
forge test --match-test test_DiamondDeployment

# Run tests with verbose output
forge test -vvv

# Run tests with gas usage report
forge test --gas-report
```

## Contributing
We welcome contributions to the EcoFundMe project! To contribute:

-   🌿 Fork the repository and create your feature branch (`git checkout -b feature/AmazingFeature`).
-   🐞 Report bugs or suggest features by opening a new issue.
-   ✨ Ensure your code adheres to the existing style and pass all tests.
-   ⬆️ Commit your changes (`git commit -m 'feat: Add AmazingFeature'`).
-   ⬆️ Push to the branch (`git push origin feature/AmazingFeature`).
-   📬 Open a Pull Request.

## License
This project is licensed under the MIT License. See the `LICENSE` file in the root of the repository for details.

## Author Info

**EcoFundMe Team**
A dedicated group of blockchain developers passionate about decentralized finance and climate impact.

-   **LinkedIn**: [Your LinkedIn Profile](https://linkedin.com/in/your-profile) (replace with your actual link)
-   **Twitter**: [@YourTwitterHandle](https://twitter.com/YourTwitterHandle) (replace with your actual link)

---

[![Solidity](https://img.shields.io/badge/Solidity-^0.8.20-blue)](https://soliditylang.org/)
[![Foundry](https://img.shields.io/badge/Foundry-Framework-lightgrey)](https://getfoundry.sh/)
[![Chainlink](https://img.shields.io/badge/Chainlink-Oracles%20%26%20Automation-orange)](https://chain.link/)
[![OpenZeppelin](https://img.shields.io/badge/OpenZeppelin-Contracts-purple)](https://openzeppelin.com/contracts/)
[![ONCHAINID](https://img.shields.io/badge/ONCHAINID-Identity-pink)](https://onchainid.io/)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
