// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {PausableUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import {RWAAssetToken} from "../src/RWAAssetToken.sol";

contract RWAAssetTokenTest is Test {
    RWAAssetToken token;
    address admin = address(0xA11CE);
    address alice = address(0xA1);
    address bob = address(0xB0B);
    address mallory = address(0xBAD);

    uint256 constant ASSET = 1;

    function setUp() public {
        RWAAssetToken impl = new RWAAssetToken();
        bytes memory init = abi.encodeCall(RWAAssetToken.initialize, (admin));
        token = RWAAssetToken(address(new ERC1967Proxy(address(impl), init)));
        vm.startPrank(admin);
        token.setAllowed(alice, true);
        token.setAllowed(bob, true);
        vm.stopPrank();
    }

    function test_issue_setsSupplyAndUri() public {
        vm.prank(admin);
        token.issue(ASSET, alice, 1000, "ipfs://deed-1");
        assertEq(token.balanceOf(alice, ASSET), 1000);
        assertEq(token.totalSupply(ASSET), 1000);
        assertEq(token.uri(ASSET), "ipfs://deed-1");
    }

    function test_issue_toUnverifiedHolder_reverts() public {
        vm.prank(admin);
        vm.expectRevert(abi.encodeWithSelector(RWAAssetToken.NotAllowed.selector, mallory));
        token.issue(ASSET, mallory, 1000, "ipfs://deed-1");
    }

    function test_reissue_reverts() public {
        vm.startPrank(admin);
        token.issue(ASSET, alice, 1000, "ipfs://deed-1");
        vm.expectRevert(abi.encodeWithSelector(RWAAssetToken.AssetAlreadyIssued.selector, ASSET));
        token.issue(ASSET, bob, 1, "ipfs://deed-1-fake");
        vm.stopPrank();
    }

    function test_batchTransfer_betweenAllowed_succeeds() public {
        vm.startPrank(admin);
        token.issue(1, alice, 1000, "ipfs://deed-1");
        token.issue(2, alice, 500, "ipfs://deed-2");
        vm.stopPrank();
        uint256[] memory ids = new uint256[](2);
        ids[0] = 1;
        ids[1] = 2;
        uint256[] memory amts = new uint256[](2);
        amts[0] = 300;
        amts[1] = 200;
        vm.prank(alice);
        token.safeBatchTransferFrom(alice, bob, ids, amts, "");
        assertEq(token.balanceOf(bob, 1), 300);
        assertEq(token.balanceOf(bob, 2), 200);
        assertEq(token.balanceOf(alice, 1), 700);
        assertEq(token.balanceOf(alice, 2), 300);
    }

    function test_batchTransfer_toUnverified_reverts() public {
        vm.startPrank(admin);
        token.issue(1, alice, 1000, "ipfs://deed-1");
        token.issue(2, alice, 500, "ipfs://deed-2");
        vm.stopPrank();
        uint256[] memory ids = new uint256[](2);
        ids[0] = 1;
        ids[1] = 2;
        uint256[] memory amts = new uint256[](2);
        amts[0] = 300;
        amts[1] = 200;
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(RWAAssetToken.NotAllowed.selector, mallory));
        token.safeBatchTransferFrom(alice, mallory, ids, amts, "");
    }

    function test_transfer_betweenAllowed_succeeds() public {
        vm.prank(admin);
        token.issue(ASSET, alice, 1000, "ipfs://deed-1");
        vm.prank(alice);
        token.safeTransferFrom(alice, bob, ASSET, 400, "");
        assertEq(token.balanceOf(alice, ASSET), 600);
        assertEq(token.balanceOf(bob, ASSET), 400);
    }

    function test_transfer_toUnverified_reverts() public {
        vm.prank(admin);
        token.issue(ASSET, alice, 1000, "ipfs://deed-1");
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(RWAAssetToken.NotAllowed.selector, mallory));
        token.safeTransferFrom(alice, mallory, ASSET, 100, "");
    }

    function test_transfer_fromRevokedHolder_reverts() public {
        vm.prank(admin);
        token.issue(ASSET, alice, 1000, "ipfs://deed-1");
        vm.prank(admin);
        token.setAllowed(alice, false); // KYC revoked (e.g. sanctions hit)
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(RWAAssetToken.NotAllowed.selector, alice));
        token.safeTransferFrom(alice, bob, ASSET, 100, "");
    }

    function test_pause_blocksTransfer() public {
        vm.prank(admin);
        token.issue(ASSET, alice, 1000, "ipfs://deed-1");
        vm.prank(admin);
        token.pause();
        vm.prank(alice);
        vm.expectRevert(PausableUpgradeable.EnforcedPause.selector);
        token.safeTransferFrom(alice, bob, ASSET, 100, "");
    }

    function test_onlyIssuer_canIssue() public {
        // expectRevert args (view calls) evaluate before prank; prank must be last before target call
        vm.expectRevert(
            abi.encodeWithSelector(IAccessControl.AccessControlUnauthorizedAccount.selector, alice, token.ISSUER_ROLE())
        );
        vm.prank(alice);
        token.issue(ASSET, alice, 1, "x");
    }

    function test_onlyCompliance_canAllowlist() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, alice, token.COMPLIANCE_ROLE()
            )
        );
        vm.prank(alice);
        token.setAllowed(mallory, true);
    }

    function test_onlyAdmin_canUpgrade() public {
        address newImpl = address(new RWAAssetToken());
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, alice, token.DEFAULT_ADMIN_ROLE()
            )
        );
        vm.prank(alice);
        token.upgradeToAndCall(newImpl, "");
    }
}
