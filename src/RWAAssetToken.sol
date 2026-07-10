// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC1155Upgradeable} from "@openzeppelin/contracts-upgradeable/token/ERC1155/ERC1155Upgradeable.sol";
import {ERC1155SupplyUpgradeable} from
    "@openzeppelin/contracts-upgradeable/token/ERC1155/extensions/ERC1155SupplyUpgradeable.sol";
import {ERC1155URIStorageUpgradeable} from
    "@openzeppelin/contracts-upgradeable/token/ERC1155/extensions/ERC1155URIStorageUpgradeable.sol";
import {AccessControlUpgradeable} from "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";

/// @title RWAAssetToken
/// @notice Tokenizes real-world assets as ERC-1155: each `id` is one asset (real estate, art,
///         luxury good), a holder's balance is their fractional ownership. The trait that makes
///         it RWA rather than a plain multi-token is a compliance gate: only allowlisted
///         (KYC-verified) addresses may hold or transfer fractions, enforced in `_update` so it
///         covers mint, transfer and batch paths alike. UUPS-upgradeable, role-separated, pausable.
/// @dev Roles: DEFAULT_ADMIN (upgrade/pause), ISSUER (mint assets), COMPLIANCE (manage allowlist).
contract RWAAssetToken is
    Initializable,
    ERC1155Upgradeable,
    ERC1155SupplyUpgradeable,
    ERC1155URIStorageUpgradeable,
    AccessControlUpgradeable,
    PausableUpgradeable,
    UUPSUpgradeable
{
    bytes32 public constant ISSUER_ROLE = keccak256("ISSUER_ROLE");
    bytes32 public constant COMPLIANCE_ROLE = keccak256("COMPLIANCE_ROLE");

    /// @notice KYC allowlist: only these addresses may hold or receive fractions.
    mapping(address => bool) public allowed;

    /// @notice Ids already issued. Supply per asset is finalized at issue — re-issue would
    ///         dilute existing fractional holders and overwrite the live deed URI.
    mapping(uint256 => bool) public finalized;

    event AllowlistSet(address indexed account, bool allowed);
    event AssetIssued(uint256 indexed id, address indexed to, uint256 fractions, string uri);

    error NotAllowed(address account);
    error AssetAlreadyIssued(uint256 id);

    uint256[49] private __gap; // storage gap for upgrade-safety of this contract's own layout

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(address admin) external initializer {
        __ERC1155_init("");
        __ERC1155Supply_init();
        __ERC1155URIStorage_init();
        __AccessControl_init();
        __Pausable_init();
        __UUPSUpgradeable_init();
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(ISSUER_ROLE, admin);
        _grantRole(COMPLIANCE_ROLE, admin);
    }

    /// @notice Add/remove a KYC-verified address. Compliance officers only.
    function setAllowed(address account, bool ok) external onlyRole(COMPLIANCE_ROLE) {
        allowed[account] = ok;
        emit AllowlistSet(account, ok);
    }

    /// @notice One-shot: mint the full `fractions` supply of a NEW asset `id` to a KYC'd holder,
    ///         pinning its deed URI. Re-issuing an existing id reverts — no dilution.
    /// @dev `to` must already be allowlisted — RWA fractions never land on an unverified holder.
    function issue(uint256 id, address to, uint256 fractions, string calldata assetUri)
        external
        onlyRole(ISSUER_ROLE)
    {
        if (finalized[id]) revert AssetAlreadyIssued(id);
        finalized[id] = true;
        _setURI(id, assetUri);
        _mint(to, id, fractions, "");
        emit AssetIssued(id, to, fractions, assetUri);
    }

    function pause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }

    /// @dev Compliance gate + pause on every balance movement. Mints (`from`==0) and burns
    ///      (`to`==0) skip the check on the zero side; every non-zero party must be allowlisted.
    function _update(address from, address to, uint256[] memory ids, uint256[] memory values)
        internal
        override(ERC1155Upgradeable, ERC1155SupplyUpgradeable)
        whenNotPaused
    {
        if (from != address(0) && !allowed[from]) revert NotAllowed(from);
        if (to != address(0) && !allowed[to]) revert NotAllowed(to);
        super._update(from, to, ids, values);
    }

    function uri(uint256 id)
        public
        view
        override(ERC1155Upgradeable, ERC1155URIStorageUpgradeable)
        returns (string memory)
    {
        return super.uri(id);
    }

    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC1155Upgradeable, AccessControlUpgradeable)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }

    function _authorizeUpgrade(address) internal override onlyRole(DEFAULT_ADMIN_ROLE) {}
}
