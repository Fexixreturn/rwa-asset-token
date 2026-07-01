// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {RWAAssetToken} from "../../src/RWAAssetToken.sol";

/// @dev Drives issue + transfers among allowlisted actors. Every path routes through `_update`,
///      so the ERC1155Supply accounting must always equal the sum of on-chain balances.
contract Handler is Test {
    RWAAssetToken public token;
    address public admin;
    address[] public actors;
    uint256[] public ids;

    constructor(RWAAssetToken _token, address _admin, address[] memory _actors) {
        token = _token;
        admin = _admin;
        actors = _actors;
        ids.push(1);
        ids.push(2);
        ids.push(3);
    }

    function issue(uint256 idSeed, uint256 actorSeed, uint256 amount) external {
        uint256 id = ids[idSeed % ids.length];
        address to = actors[actorSeed % actors.length];
        amount = bound(amount, 1, 1e24);
        vm.prank(admin);
        token.issue(id, to, amount, "ipfs://deed");
    }

    function transfer(uint256 idSeed, uint256 fromSeed, uint256 toSeed, uint256 amount) external {
        uint256 id = ids[idSeed % ids.length];
        address from = actors[fromSeed % actors.length];
        address to = actors[toSeed % actors.length];
        uint256 bal = token.balanceOf(from, id);
        if (bal == 0) return;
        amount = bound(amount, 1, bal);
        vm.prank(from);
        token.safeTransferFrom(from, to, id, amount, "");
    }

    function actorCount() external view returns (uint256) {
        return actors.length;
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
        for (uint256 j; j < 3; ++j) {
            uint256 id = handler.idAt(j);
            uint256 sum;
            for (uint256 i; i < handler.actorCount(); ++i) {
                sum += token.balanceOf(handler.actorAt(i), id);
            }
            assertEq(sum, token.totalSupply(id));
        }
    }
}
