// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {RWAAssetToken} from "../../src/RWAAssetToken.sol";

/// @dev Drives issue + transfers among allowlisted actors, revokes KYC mid-run, and attempts
///      transfers to a never-allowlisted outsider (must revert). Every path routes through
///      `_update`. Revert-free by design (fail_on_revert = true): illegal moves are either
///      skipped or wrapped in expectRevert.
contract Handler is Test {
    RWAAssetToken public token;
    address public admin;
    address public constant OUTSIDER = address(0x0BAD); // never allowlisted
    address[] public actors;
    uint256[] public ids;
    uint256 internal nextId = 1;

    constructor(RWAAssetToken _token, address _admin, address[] memory _actors) {
        token = _token;
        admin = _admin;
        actors = _actors;
    }

    /// @dev Each issue mints a fresh id — ids are finalized at issue, re-issue reverts.
    function issue(uint256 actorSeed, uint256 amount) external {
        address to = actors[actorSeed % actors.length];
        if (!token.allowed(to)) return; // KYC may have been revoked mid-run
        amount = bound(amount, 1, 1e24);
        uint256 id = nextId++;
        ids.push(id);
        vm.prank(admin);
        token.issue(id, to, amount, "ipfs://deed");
    }

    function transfer(uint256 idSeed, uint256 fromSeed, uint256 toSeed, uint256 amount) external {
        if (ids.length == 0) return;
        uint256 id = ids[idSeed % ids.length];
        address from = actors[fromSeed % actors.length];
        address to = actors[toSeed % actors.length];
        if (!token.allowed(from) || !token.allowed(to)) return; // gate would revert
        uint256 bal = token.balanceOf(from, id);
        if (bal == 0) return;
        amount = bound(amount, 1, bal);
        vm.prank(from);
        token.safeTransferFrom(from, to, id, amount, "");
    }

    /// @dev Revoke an actor's KYC mid-run — their balance freezes, gate must hold from then on.
    function revoke(uint256 actorSeed) external {
        vm.prank(admin);
        token.setAllowed(actors[actorSeed % actors.length], false);
    }

    /// @dev Attempt to move fractions to a never-allowlisted outsider — must always revert.
    function transferToOutsider(uint256 idSeed, uint256 fromSeed, uint256 amount) external {
        if (ids.length == 0) return;
        uint256 id = ids[idSeed % ids.length];
        address from = actors[fromSeed % actors.length];
        uint256 bal = token.balanceOf(from, id);
        if (bal == 0) return;
        amount = bound(amount, 1, bal);
        address bad = token.allowed(from) ? OUTSIDER : from; // gate flags `from` first if revoked
        vm.prank(from);
        vm.expectRevert(abi.encodeWithSelector(RWAAssetToken.NotAllowed.selector, bad));
        token.safeTransferFrom(from, OUTSIDER, id, amount, "");
    }

    function actorCount() external view returns (uint256) {
        return actors.length;
    }

    function idCount() external view returns (uint256) {
        return ids.length;
    }

    function idAt(uint256 i) external view returns (uint256) {
        return ids[i];
    }

    function actorAt(uint256 i) external view returns (address) {
        return actors[i];
    }
}

contract InvariantRWATest is Test {
    RWAAssetToken token;
    Handler handler;
    address admin = address(0xA11CE);

    function setUp() public {
        RWAAssetToken impl = new RWAAssetToken();
        bytes memory init = abi.encodeCall(RWAAssetToken.initialize, (admin));
        token = RWAAssetToken(address(new ERC1967Proxy(address(impl), init)));

        address[] memory actors = new address[](4);
        actors[0] = address(0xA1);
        actors[1] = address(0xB0B);
        actors[2] = address(0xC0C);
        actors[3] = address(0xD0D);
        vm.startPrank(admin);
        for (uint256 i; i < actors.length; ++i) {
            token.setAllowed(actors[i], true);
        }
        vm.stopPrank();

        handler = new Handler(token, admin, actors);
        targetContract(address(handler));
    }

    /// @notice For each asset id, ERC1155Supply total == sum of all actor balances. No leak, no mint drift.
    function invariant_supplyEqualsSumOfBalances() public view {
        for (uint256 j; j < handler.idCount(); ++j) {
            uint256 id = handler.idAt(j);
            uint256 sum;
            for (uint256 i; i < handler.actorCount(); ++i) {
                sum += token.balanceOf(handler.actorAt(i), id);
            }
            assertEq(sum, token.totalSupply(id));
        }
    }

    /// @notice A never-allowlisted address holds zero of every asset — the gate never leaks
    ///         fractions outside KYC. (Revoked holders keep a frozen balance by design;
    ///         compliance recovery is documented as out of scope.)
    function invariant_outsiderHoldsNothing() public view {
        for (uint256 j; j < handler.idCount(); ++j) {
            assertEq(token.balanceOf(handler.OUTSIDER(), handler.idAt(j)), 0);
        }
    }
}
