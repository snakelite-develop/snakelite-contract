
pragma solidity ^0.8.20;

import {Skill3Base} from "./skill-base.sol";
import {Skill3House} from "./skill3-house.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

using SafeERC20 for IERC20;

contract Skill3HouseFactory {

    error InvalidTreasury();
    error NotTreasuryCaller();
    error InvalidTokenInput();
    error InvalidOperatorInput();
    error NoBalanceToWithdraw();

    event Skill3HouseCreated(address indexed owner, address contractAddress);
    event TreasuryTransferred(address indexed oldTreasury, address indexed newTreasury);

    address public treasury;

    constructor(address _treasury) {
        if (_treasury == address(0)) revert InvalidTreasury();
        treasury = _treasury;
    }

    modifier onlyTreasury() {
        if (msg.sender != treasury) revert NotTreasuryCaller();
        _;
    }

    function transferTreasury(address newTreasury) external onlyTreasury {
        if (newTreasury == address(0)) revert InvalidTreasury();
        address oldTreasury = treasury;
        treasury = newTreasury;
        emit TreasuryTransferred(oldTreasury, newTreasury);
    }

    function deploySkill3House(
        address _owner,
        address _betToken,
        address _stakeToken,
        address _operator,
        address _treasury
    ) public {
        if (_betToken == address(0)) revert InvalidTokenInput();
        if (_operator == address(0)) revert InvalidOperatorInput();
        if (_treasury == address(0)) revert InvalidTreasury();

        uint8 betDecimals = IERC20Metadata(_betToken).decimals();
        uint256 deployAmount = 1 * (10 ** uint256(betDecimals));

        IERC20(_betToken).safeTransferFrom(_owner, address(this), deployAmount);

        Skill3House instance = new Skill3House(_betToken, _stakeToken, _operator, _treasury);
        instance.transferOwnership(msg.sender);

        emit Skill3HouseCreated(_owner, address(instance));
    }

    function withdrawToken(address _token) public onlyTreasury {
        uint256 balance = IERC20(_token).balanceOf(address(this));
        if (balance == 0) revert NoBalanceToWithdraw();
        IERC20(_token).safeTransfer(treasury, balance);
    }
}
