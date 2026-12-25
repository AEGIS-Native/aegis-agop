// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.39;

import { Test } from "forge-std/Test.sol";
import { AgopToken } from "../contracts/AgopToken.sol";

contract AgopTokenTest is Test {
    AgopToken token;
    address controller = address(0xC0);
    address alice = address(0xA1);
    address aliceClone = address(0xA2);
    address bob = address(0xB1);
    bytes32 constant PERSON_ALICE = keccak256("person:alice");
    bytes32 constant PERSON_BOB = keccak256("person:bob");

    uint256 constant CAP = 1_000_000 ether;
    uint256 constant START = 1_800_000_000;
    uint256 constant ERA_DUR = 365 days;
    uint256 constant ERA_COUNT = 8;
    uint256 constant PERSON_CAP = 100_000 ether;

    function setUp() public {
        vm.warp(START);
        token = new AgopToken(CAP, START, ERA_DUR, ERA_COUNT, PERSON_CAP, controller);
    }

    function test_HalvingBudgetsNeverExceedCap() public view {
        uint256 sum = 0;
        for (uint256 e = 0; e < ERA_COUNT; e++) {
            uint256 b = token.eraBudget(e);
            assertEq(b, CAP >> (e + 1));
            sum += b;
        }
        assertLe(sum, CAP);
        assertEq(token.eraBudget(ERA_COUNT), 0);
    }

    function test_MintHappyPathAndErc20() public {
        vm.prank(controller);
        uint256 era = token.mintReward(PERSON_ALICE, alice, 1000 ether, keccak256("work:1"));
        assertEq(era, 0);
        assertEq(token.balanceOf(alice), 1000 ether);
        assertEq(token.totalSupply(), 1000 ether);
        assertEq(token.eraMinted(0), 1000 ether);
        assertEq(token.personMintedInEra(0, PERSON_ALICE), 1000 ether);

        vm.prank(alice);
        assertTrue(token.transfer(bob, 250 ether));
        assertEq(token.balanceOf(alice), 750 ether);
        assertEq(token.balanceOf(bob), 250 ether);

        vm.prank(bob);
        assertTrue(token.approve(alice, 100 ether));
        vm.prank(alice);
        assertTrue(token.transferFrom(bob, aliceClone, 100 ether));
        assertEq(token.balanceOf(aliceClone), 100 ether);
        assertEq(token.allowance(bob, alice), 0);
    }

    function test_Attack_UnauthorizedMint() public {
        vm.prank(alice);
        vm.expectRevert(AgopToken.Unauthorized.selector);
        token.mintReward(PERSON_ALICE, alice, 1 ether, keccak256("work:unauth"));
    }

    function test_Attack_ReplaySameWorkRef() public {
        bytes32 ref = keccak256("work:dup");
        vm.prank(controller);
        token.mintReward(PERSON_ALICE, alice, 10 ether, ref);

        // Even in a different era and for a different person/wallet, same workRef must revert.
        vm.warp(START + ERA_DUR);
        vm.prank(controller);
        vm.expectRevert(AgopToken.WorkAlreadyMinted.selector);
        token.mintReward(PERSON_BOB, bob, 10 ether, ref);
    }

    function test_Attack_SybilClonesShareOnePersonCap() public {
        vm.prank(controller);
        token.mintReward(PERSON_ALICE, alice, PERSON_CAP, keccak256("work:a1"));

        // Clone wallet of same controlling person is refused in the same era.
        vm.prank(controller);
        vm.expectRevert(AgopToken.PersonCapExceeded.selector);
        token.mintReward(PERSON_ALICE, aliceClone, 1, keccak256("work:a2"));

        // Next era resets the per-person era cap.
        vm.warp(START + ERA_DUR);
        vm.prank(controller);
        uint256 era = token.mintReward(PERSON_ALICE, aliceClone, 50 ether, keccak256("work:a3"));
        assertEq(era, 1);
    }

    function test_UnusedEraBudgetExpiresNoRollover() public {
        // Mint only 1,000 in era 0 (budget is 500,000).
        vm.prank(controller);
        token.mintReward(PERSON_ALICE, alice, 1000 ether, keccak256("work:e0"));
        assertEq(token.eraRemaining(0), 499_000 ether);

        // Move into era 1 (budget is 250,000; era 0 leftover expired!).
        vm.warp(START + ERA_DUR);
        assertEq(token.eraRemaining(0), 0);
        assertEq(token.eraRemaining(1), 250_000 ether);

        // Trying to mint 250,001 in era 1 reverts even though 499,000 went unused in era 0.
        AgopToken bigCap = new AgopToken(CAP, START, ERA_DUR, ERA_COUNT, 600_000 ether, controller);
        vm.warp(START + ERA_DUR);
        vm.prank(controller);
        vm.expectRevert(AgopToken.EraBudgetExceeded.selector);
        bigCap.mintReward(PERSON_ALICE, alice, 250_001 ether, keccak256("work:rollover"));
    }

    function test_BeforeStartAndAfterAllErasRevert() public {
        vm.warp(START - 1);
        vm.prank(controller);
        vm.expectRevert(AgopToken.ErasNotStarted.selector);
        token.mintReward(PERSON_ALICE, alice, 1 ether, keccak256("work:early"));

        vm.warp(START + ERA_DUR * ERA_COUNT);
        vm.prank(controller);
        vm.expectRevert(AgopToken.ErasEnded.selector);
        token.mintReward(PERSON_ALICE, alice, 1 ether, keccak256("work:late"));
    }

    function test_ZeroAndInvalidConfigGuards() public {
        vm.expectRevert(AgopToken.InvalidConfig.selector);
        new AgopToken(0, START, ERA_DUR, ERA_COUNT, PERSON_CAP, controller);
        vm.expectRevert(AgopToken.InvalidConfig.selector);
        new AgopToken(CAP, START, 0, ERA_COUNT, PERSON_CAP, controller);
        vm.expectRevert(AgopToken.InvalidConfig.selector);
        new AgopToken(CAP, START, ERA_DUR, 0, PERSON_CAP, controller);
        vm.expectRevert(AgopToken.InvalidConfig.selector);
        new AgopToken(CAP, START, ERA_DUR, 33, PERSON_CAP, controller);
        vm.expectRevert(AgopToken.InvalidConfig.selector);
        new AgopToken(CAP, START, ERA_DUR, ERA_COUNT, CAP + 1, controller);
        vm.expectRevert(AgopToken.ZeroAddress.selector);
        new AgopToken(CAP, START, ERA_DUR, ERA_COUNT, PERSON_CAP, address(0));

        vm.prank(controller);
        vm.expectRevert(AgopToken.ZeroAddress.selector);
        token.mintReward(PERSON_ALICE, address(0), 1, keccak256("w"));
        vm.prank(controller);
        vm.expectRevert(AgopToken.ZeroId.selector);
        token.mintReward(bytes32(0), alice, 1, keccak256("w"));
        vm.prank(controller);
        vm.expectRevert(AgopToken.ZeroId.selector);
        token.mintReward(PERSON_ALICE, alice, 1, bytes32(0));
        vm.prank(controller);
        vm.expectRevert(AgopToken.ZeroAmount.selector);
        token.mintReward(PERSON_ALICE, alice, 0, keccak256("w"));
    }
}
