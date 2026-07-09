
pragma solidity ^0.8.20;

import {Skill3Core} from "./skill3-core.sol";

contract Skill3CoreFactory {
    error InvalidTreasury();
    error InvalidOperatorInput();

    event Skill3CoreCreated(address indexed owner, address contractAddress);

    function deploySkill3Core(address _betToken, address _stakeToken, address _operator, address _treasury) public {
        if (_operator == address(0)) revert InvalidOperatorInput();
        if (_treasury == address(0)) revert InvalidTreasury();

        Skill3Core instance = new Skill3Core(_betToken,
            _stakeToken, _operator, _treasury);

        instance.transferOwnership(msg.sender);

        emit Skill3CoreCreated(msg.sender, address(instance));
    }
}
