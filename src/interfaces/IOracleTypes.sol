pragma solidity ^0.8.20;

interface IOracleTypes {
    enum OracleType {
        NONE,
        PRICE_FEED,
        ATTESTATION,
        ZK_PROOF,
        LOCATION,
        AI,
        COMPLIANCE
    }
}
