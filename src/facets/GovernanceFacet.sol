// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {LibAppStorage} from "../libraries/LibAppStorage.sol";
import {LibDiamond} from "../libraries/LibDiamond.sol";

/// @title GovernanceFacet
/// @notice Platform-level governance and administrative controls.
/// @dev Uses AppStorage via the Diamond Storage pattern.
///      Every state change is admin/governance-gated.
///      Append-only. NEVER reorder storage in LibAppStorage.
contract GovernanceFacet {
    /// -----------------------------------------------------------------------
    /// Events
    /// -----------------------------------------------------------------------

    event GovernanceUpdated(address indexed oldGov, address indexed newGov);
    event AdminUpdated(address indexed oldAdmin, address indexed newAdmin);
    event OperatorSet(address indexed operator, bool indexed active);
    event OracleProviderSet(bytes32 indexed serviceId, address indexed provider);
    event TrustedClaimIssuerSet(address indexed issuer, bool indexed active);
    event FacetRegistrySet(bytes32 indexed key, address indexed facetAddr);

    error GovernanceFacet_NotContractOwner();

    /// -----------------------------------------------------------------------
    /// Internal Storage Access
    /// -----------------------------------------------------------------------

    function s() internal pure returns (LibAppStorage.AppStorage storage ds) {
        bytes32 position = LibAppStorage.APP_STORAGE_POSITION;
        assembly {
            ds.slot := position
        }
    }

    /// -----------------------------------------------------------------------
    /// Modifiers
    /// -----------------------------------------------------------------------

    modifier onlyAdmin() {
        if (msg.sender != s().admin) revert GovernanceFacet_NotContractOwner();
        _;
    }

    modifier onlyGovernance() {
        if (msg.sender != s().governanceAddress) revert GovernanceFacet_NotContractOwner();
        _;
    }

    modifier onlyGovOrAdmin() {
        LibAppStorage.AppStorage storage ds = s();
        if (msg.sender != ds.admin && msg.sender != ds.governanceAddress) {
            revert GovernanceFacet_NotContractOwner();
        }
        _;
    }

    /// -----------------------------------------------------------------------
    /// View Functions
    /// -----------------------------------------------------------------------

    function getAdmin() external view returns (address) {
        return s().admin;
    }

    function getGovernance() external view returns (address) {
        return s().governanceAddress;
    }

    function isOperator(address op) external view returns (bool) {
        return s().operators[op];
    }

    function getOracleProvider(bytes32 serviceId) external view returns (address) {
        return s().oracleProviders[serviceId];
    }

    function getFacetRegistry(bytes32 key) external view returns (address) {
        return s().facetRegistry[key];
    }

    /// -----------------------------------------------------------------------
    /// Governance Mutations
    /// -----------------------------------------------------------------------

    /// @notice Updates the governance address (DAO multisig, timelock)
    function setGovernance(address newGov) external onlyGovOrAdmin {
        require(newGov != address(0), "INVALID_GOV");

        LibAppStorage.AppStorage storage ds = s();
        address oldGov = ds.governanceAddress;

        ds.governanceAddress = newGov;

        emit GovernanceUpdated(oldGov, newGov);
    }

    /// @notice Updates the platform admin (ops multisig)
    function setAdmin(address newAdmin) external onlyGovOrAdmin {
        require(newAdmin != address(0), "INVALID_ADMIN");

        LibAppStorage.AppStorage storage ds = s();
        address oldAdmin = ds.admin;

        ds.admin = newAdmin;

        emit AdminUpdated(oldAdmin, newAdmin);
    }

    /// -----------------------------------------------------------------------
    /// Operator Controls (permitted to execute sensitive workflows)
    /// -----------------------------------------------------------------------

    function setOperator(address operator, bool active) external onlyGovOrAdmin {
        require(operator != address(0), "INVALID_OPERATOR");

        s().operators[operator] = active;

        emit OperatorSet(operator, active);
    }

    /// -----------------------------------------------------------------------
    /// Oracle Registry Controls
    /// -----------------------------------------------------------------------

    function setOracleProvider(bytes32 serviceId, address provider) external onlyGovOrAdmin {
        require(provider != address(0), "INVALID_PROVIDER");
        s().oracleProviders[serviceId] = provider;

        emit OracleProviderSet(serviceId, provider);
    }

    /// -----------------------------------------------------------------------
    /// Identity / ONCHAINID Governance
    /// -----------------------------------------------------------------------

    function setTrustedClaimIssuer(address issuer, bool active) external onlyGovOrAdmin {
        require(issuer != address(0), "INVALID_ISSUER");

        s().trustedClaimIssuer[issuer] = active;

        emit TrustedClaimIssuerSet(issuer, active);
    }

    /// -----------------------------------------------------------------------
    /// Facet Registry — key/value mapping for external tooling
    /// -----------------------------------------------------------------------

    function setFacetRegistry(bytes32 key, address facetAddress) external onlyGovOrAdmin {
        require(facetAddress != address(0), "INVALID_FACET");
        s().facetRegistry[key] = facetAddress;

        emit FacetRegistrySet(key, facetAddress);
    }
}
