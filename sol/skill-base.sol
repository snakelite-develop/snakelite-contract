
pragma solidity ^0.8.20;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Strings} from "@openzeppelin/contracts/utils/Strings.sol";

using Strings for address;
using SafeERC20 for IERC20;
using Strings for uint256;

abstract contract Skill3Base is Ownable, ReentrancyGuard {

    error InvalidAddress();
    error InvalidToken();

    error NotOperator();
    error NotTreasury();

    error InvalidAmount();
    error NoBalance();
    error NotGenesis();
    error MaxDealersReached();
    error PoolCapExceeded();
    error ZeroNAVPrice();
    error InconsistentShares();
    error InconsistentPoolAmount();
    error NoRewardBalance();
    error StakerNoSkillBalance();

    error StakeTokenNotConfigured();
    error StakeTokenAlreadyConfigured();
    error NoRewardsToDistribute();
    error NoActiveStakes();
    error InvalidStakeToken();

    error MarketNotFound();
    error TooEarly(string action);
    error WrongMarketStatus();
    error BettingPaused();
    error InvalidDir();
    error MinLimitReached();
    error MarketNotReady(string action);
    error BetIdCollision();
    error DirectionMismatch();
    error BetsNotFullySettled();
    error InsufficientBalance();

    error InvalidReferrerAddress();
    error CannotSelfRefer();
    error AlreadyReferred();

    error RatioTooHigh();

    error MaxInitialExceeded();

    error PoolTooSmall();

    uint256 public constant BASIS_POINTS_UNIT = 1e4;

    IERC20 public bettingToken;
    uint256 public BET_TOKEN_UNIT = 1e6;
    IERC20 public stakeToken;
    uint256 public STAKE_TOKEN_UNIT = 1e6;

    mapping(address => bool) public operators;
    address public treasury;

    bool public pausedBet = false;

    uint256 public maxDealerCount = 0;
    uint256 public maxPoolAmount = 0;
    uint256 public balanceThreshold = 0;
    uint256 public minDepositAmount = 0;
    uint256 public withdrawTaxRatio = 100;

    uint256 public minBetAmount = 0;
    uint256 public marketInitialAmount = 0;
    uint256 public maxInitialAmountRatio = 1000;
    uint256 public openMarketCount = 0;

    enum MarketStatus {
        Open,
        Locked,
        Aborted,
        Closed,
        Settled
    }

    enum MarketResult {
        Wait,
        Long,
        Short,
        Draw
    }

    enum BetDir {
        Long,
        Short
    }

    enum BetStatus {
        Wait,
        Win,
        Lose,
        Draw,
        Aborted
    }

    struct MarketStatusData {
        uint256 lockValue;
        uint256 resultValue;

        MarketResult result;
        MarketStatus status;

        uint256 unsettledBetCount;
    }

    struct MarketPool {

        uint256 betLong;
        uint256 betShort;
        uint256 baseLong;
        uint256 baseShort;
        uint256 totalLong;
        uint256 totalShort;

        uint256 oddsLong;
        uint256 oddsShort;
    }

    struct MarketReward {
        uint256 poolReward;
        uint256 protocolReward;
        uint256 oracleReward;
        uint256 stakedReward;

        uint256 distributableReward;
        uint256 settledReward;
    }

    struct Market {
        string target;
        string gameType;
        string epoch;

        uint256 lockTime;
        uint256 resultTime;

        MarketStatusData statusData;
        MarketPool pool;
        MarketReward reward;
    }

    mapping(string => Market) public markets;

    struct DealerInfo {
        uint256 shares;
        uint256 balance;
        uint256 pendingAmount;
        uint256 pendingShares;
    }

    uint256 public totalShares = 0;
    uint256 public navPrice = 0;
    uint256 public dealerCount = 0;

    mapping(address => DealerInfo) public dealers;

    enum BetSide {
        Null,
        Long,
        Short
    }

    mapping(address => mapping(string => BetSide)) public playerFirstBet;

    struct Bet {
        address user;
        string marketId;

        string target;
        string gameType;
        string epoch;

        BetDir dir;
        uint256 amount;

        uint256 fee;
        uint256 netAmount;

        BetStatus status;
        uint256 reward;
    }

    mapping(address => uint256) public userBalances;
    mapping(string => Bet) public userBets;

    uint256 public referralRewardRatio = 1000;

    mapping(address => address) public referrers;
    mapping(address => uint256) public referralCount;
    mapping(address => uint256) public referralBalances;

    struct StakerInfo {
        uint256 stakedAmount;
        uint256 stakedBalance;
        uint256 rewardBalance;
        uint256 balance;
        uint256 pendingStake;
        uint256 pendingUnStake;
    }

    uint256 public totalStakedAmount = 0;
    mapping(address => StakerInfo) public stakers;

    uint256 public stakedRewardCycleId = 0;
    uint256 public stakedRewardCycleAmount = 0;
    uint256 public stakedRewardCycleStaked = 0;
    mapping(address => uint256) public stakerLastRewardCycle;

    uint256 public feeBalance = 0;

    uint256 public TIER_BRONZE = 0;
    uint256 public TIER_SILVER = 0;
    uint256 public TIER_GOLD = 0;
    uint256 public TIER_DIAMOND = 0;

    uint256 public feeRatio = 100;
    uint256 public feeRatioBronze = 90;
    uint256 public feeRatioSilver = 75;
    uint256 public feeRatioGold = 60;
    uint256 public feeRatioDiamond = 50;

    uint256 public protocolRatio = 200;
    uint256 public protocolBalance = 0;

    uint256 public oracleRatio = 100;
    uint256 public oracleBalance = 0;

    uint256 public poolRatio = 500;
    uint256 public poolAmount = 0;

    uint256 public stakedRewardRatio = 100;
    uint256 public stakedRewardBalance = 0;

    event SetOperator(address indexed operator, bool status);
    event TreasuryTransferred(address indexed oldTreasury, address indexed newTreasury);

    event ParamsUpdated(string key, uint256 oldValue, uint256 newValue);
    event FeeRatioUpdated(uint256 feeRatio, uint256 feeRatioBronze, uint256 feeRatioSilver, uint256  feeRatioGold, uint256  feeRatioDiamond);

    event TierUpdated(uint256 tierBronze, uint256 tierSilver, uint256 tierGold, uint256 tierDiamond);

    event GenesisDeposit(address indexed dealer, uint256 amount, uint256 shares);

    event NavUpdated(uint256 poolAmount, uint256 totalShares, uint256 oldNavPrice, uint256 newNavPrice);

    event DealerDepositRequest(address indexed dealer, uint256 amount);
    event DealerWithdrawRequest(address indexed dealer, uint256 shares);
    event DealerSettled(address indexed dealer, uint256 navPrice, uint256 oldShares, uint256 newShares, uint256 oldBalance, uint256 newBalance);
    event DealerWithdraw(address indexed dealer, uint256 amount);

    event StakeRequest(address indexed staker, uint256 amount);
    event UnStakeRequest(address indexed staker, uint256 amount);
    event StakerSettled(address indexed staker, uint256 newStakedAmount, uint256 newRewardBalance, uint256 newSkillBalance);
    event StakerRewardWithdraw(address indexed staker, uint256 amount);
    event StakerSkillWithdraw(address indexed staker, uint256 amount);

    event MarketCreated(string marketId, uint256 lockTime, uint256 resultTime);
    event MarketLocked(string marketId, uint256 lockTime, uint256 resultTime, uint256 lockValue, uint256 oddsLong, uint256 oddsShort);
    event MarketClosed(string marketId, uint256 lockTime, uint256 resultTime, uint256 lockValue, uint256 resultValue, MarketResult result);
    event MarketSettled(string marketId, uint256 lockTime, uint256 resultTime, uint256 settledReward);
    event MarketAborted(string marketId, uint256 lockTime, uint256 resultTime);

    event BetPlaced(address indexed user, string marketId, string betId, uint256 amount, uint256 fee, uint256 netAmount, BetDir dir);
    event BetSettled(address indexed user, string marketId, string betId, uint256 amount, BetDir dir, BetStatus betResult, uint256 reward);

    event UserWithdraw(address indexed user, uint256 amount, uint256 oldBalances, uint256 newBalances);

    event PlatformWithdraw(address indexed to, uint256 amount, uint256 oldBalances, uint256 newBalances);

    event ProtocolWithdraw(address indexed to, uint256 amount, uint256 oldBalances, uint256 newBalances);
    event OracleWithdraw(address indexed to, uint256 amount, uint256 oldBalances, uint256 newBalances);

    event Referred(address indexed user, address indexed referrer);

    event ReferralRewardEarned(address indexed user, address indexed referrer, uint256 amount);
    event ReferralRewardWithdraw(address indexed referrer, uint256 amount);

    event OddsUpdated(string marketId, uint256 oddsLong, uint256 oddsShort);
    event StakeTokenUpdated(address indexed oldToken, address indexed newToken);

    modifier onlyOperator() {
        if (!operators[msg.sender] && msg.sender != owner()) revert NotOperator();
        _;
    }

    modifier onlyTreasury() {
        if (msg.sender != treasury) revert NotTreasury();
        _;
    }

    modifier whenStakeTokenConfigured() {
        if (!_isStakeTokenConfigured()) revert StakeTokenNotConfigured();
        _;
    }

    constructor(address _betToken, address _stakeToken, address _operator, address _treasury) Ownable(msg.sender) {
        if (_betToken == address(0)) revert InvalidAddress();
        if (_operator == address(0)) revert InvalidAddress();
        if (_treasury == address(0)) revert InvalidAddress();

        bettingToken = IERC20(_betToken);
        treasury = _treasury;

        operators[_operator] = true;
        emit SetOperator(_operator, true);

        uint8 betDecimals = IERC20Metadata(_betToken).decimals();
        BET_TOKEN_UNIT = 10 ** uint256(betDecimals);

        _applyStakeToken(_stakeToken);

        balanceThreshold = 0 * BET_TOKEN_UNIT;
        minDepositAmount = 1000 * BET_TOKEN_UNIT;

        minBetAmount = 5 * BET_TOKEN_UNIT;
        marketInitialAmount = 250 * BET_TOKEN_UNIT;

        navPrice = BET_TOKEN_UNIT;
    }

    function _isStakeTokenConfigured() internal view returns (bool) {
        return address(stakeToken) != address(0);
    }

    function _applyStakeToken(address _stakeToken) internal {
        stakeToken = IERC20(_stakeToken);

        if (_stakeToken == address(0)) {
            STAKE_TOKEN_UNIT = 1e6;
        } else {
            uint8 stakeDecimals = IERC20Metadata(_stakeToken).decimals();
            STAKE_TOKEN_UNIT = 10 ** uint256(stakeDecimals);
        }

        TIER_BRONZE = 1000 * STAKE_TOKEN_UNIT;
        TIER_SILVER = 5000 * STAKE_TOKEN_UNIT;
        TIER_GOLD = 25000 * STAKE_TOKEN_UNIT;
        TIER_DIAMOND = 100000 * STAKE_TOKEN_UNIT;
    }

    function setStakeToken(address _stakeToken) external onlyOwner {
        if (address(stakeToken) != address(0)) revert StakeTokenAlreadyConfigured();
        if (_stakeToken == address(0)) revert InvalidAddress();
        _applyStakeToken(_stakeToken);
        emit StakeTokenUpdated(address(0), _stakeToken);
    }

    function setOperator(address _op, bool _status) external onlyOwner {
        if (_op == address(0)) revert InvalidAddress();

        operators[_op] = _status;
        emit SetOperator(_op, operators[_op]);
    }

    function transferTreasury(address newTreasury) external onlyTreasury {
        if (newTreasury == address(0)) revert InvalidAddress();
        address oldTreasury = treasury;
        treasury = newTreasury;
        emit TreasuryTransferred(oldTreasury, newTreasury);
    }

    function setPausedBet(bool _status) external onlyOwner {
        bool oldValue = pausedBet;
        pausedBet = _status;
        emit ParamsUpdated("pausedBet", oldValue ? 1 : 0, pausedBet ? 1 : 0);
    }

    function setDealerParams(
        uint256 _maxDealerCount,
        uint256 _maxPoolAmount,
        uint256 _balanceThreshold,
        uint256 _minDepositAmount,
        uint256 _withdrawTaxRatio) external onlyOwner {

        if (_withdrawTaxRatio > BASIS_POINTS_UNIT) revert RatioTooHigh();

        uint256 old = maxDealerCount;
        if (old != _maxDealerCount) {
            maxDealerCount = _maxDealerCount;
            emit ParamsUpdated("maxDealerCount", old, maxDealerCount);
        }

        old = maxPoolAmount;
        if (old != _maxPoolAmount) {
            maxPoolAmount = _maxPoolAmount;
            emit ParamsUpdated("maxPoolAmount", old, maxPoolAmount);
        }

        old = balanceThreshold;
        if (old != _balanceThreshold) {
            balanceThreshold = _balanceThreshold;
            emit ParamsUpdated("balanceThreshold", old, balanceThreshold);
        }

        old = minDepositAmount;
        if (old != _minDepositAmount) {
            minDepositAmount = _minDepositAmount;
            emit ParamsUpdated("minDepositAmount", old, minDepositAmount);
        }

        old = withdrawTaxRatio;
        if (old != _withdrawTaxRatio) {
            withdrawTaxRatio = _withdrawTaxRatio;
            emit ParamsUpdated("withdrawTaxRatio", old, withdrawTaxRatio);
        }
    }

    function setGameParams(uint256 _minBetAmount, uint256 _marketInitialAmount, uint256 _maxInitialAmountRatio) external onlyOwner {
        if (_maxInitialAmountRatio > BASIS_POINTS_UNIT) revert RatioTooHigh();

        uint256 old = minBetAmount;
        if (old != _minBetAmount) {
            minBetAmount = _minBetAmount;
            emit ParamsUpdated("minBetAmount", old, minBetAmount);
        }

        old = marketInitialAmount;
        if (old != _marketInitialAmount) {
            marketInitialAmount = _marketInitialAmount;
            emit ParamsUpdated("marketInitialAmount", old, marketInitialAmount);
        }

        old = maxInitialAmountRatio;
        if (old != _maxInitialAmountRatio) {
            maxInitialAmountRatio = _maxInitialAmountRatio;
            emit ParamsUpdated("maxInitialAmountRatio", old, maxInitialAmountRatio);
        }
    }

    function setReferralRewardRatio(uint256 _ratio) external onlyOwner {
        if (_ratio > BASIS_POINTS_UNIT) revert RatioTooHigh();
        uint256 old = referralRewardRatio;
        referralRewardRatio = _ratio;
        emit ParamsUpdated("referralRewardRatio", old, _ratio);
    }

    function setFeeRatio(uint256 _feeRatio,
        uint256 _feeRatioBronze,
        uint256 _feeRatioSilver,
        uint256 _feeRatioGold,
        uint256 _feeRatioDiamond) external onlyOwner {

        if (_feeRatio > BASIS_POINTS_UNIT
        || _feeRatioBronze > BASIS_POINTS_UNIT
        || _feeRatioSilver > BASIS_POINTS_UNIT
        || _feeRatioGold > BASIS_POINTS_UNIT
            || _feeRatioDiamond > BASIS_POINTS_UNIT
        ) revert RatioTooHigh();

        feeRatio = _feeRatio;
        feeRatioBronze = _feeRatioBronze;
        feeRatioSilver = _feeRatioSilver;
        feeRatioGold = _feeRatioGold;
        feeRatioDiamond = _feeRatioDiamond;

        emit FeeRatioUpdated(feeRatio, feeRatioBronze, feeRatioSilver, feeRatioGold, feeRatioDiamond);
    }

    function setTierLevel(uint256 _tierBronze, uint256 _tierSilver, uint256 _tierGold, uint256 _tierDiamond) external onlyOwner {
        TIER_BRONZE = _tierBronze;
        TIER_SILVER = _tierSilver;
        TIER_GOLD = _tierGold;
        TIER_DIAMOND = _tierDiamond;
        emit TierUpdated(TIER_BRONZE, TIER_SILVER, TIER_GOLD, TIER_DIAMOND);
    }

    function setProfitParams(uint256 _protocolRatio,
        uint256 _oracleRatio,
        uint256 _poolRatio,
        uint256 _stakedRewardRatio) external onlyOwner {

        if (_protocolRatio > BASIS_POINTS_UNIT
        || _oracleRatio > BASIS_POINTS_UNIT
        || _poolRatio > BASIS_POINTS_UNIT
        || _stakedRewardRatio > BASIS_POINTS_UNIT
            || _protocolRatio + _oracleRatio + _poolRatio + _stakedRewardRatio > BASIS_POINTS_UNIT
        ) revert RatioTooHigh();

        uint256 old = protocolRatio;
        if (old != _protocolRatio) {
            protocolRatio = _protocolRatio;
            emit ParamsUpdated("protocolRatio", old, protocolRatio);
        }
        old = oracleRatio;
        if (old != _oracleRatio) {
            oracleRatio = _oracleRatio;
            emit ParamsUpdated("oracleRatio", old, oracleRatio);
        }
        old = poolRatio;
        if (old != _poolRatio) {
            poolRatio = _poolRatio;
            emit ParamsUpdated("poolRatio", old, poolRatio);
        }
        old = stakedRewardRatio;
        if (old != _stakedRewardRatio) {
            stakedRewardRatio = _stakedRewardRatio;
            emit ParamsUpdated("stakedRewardRatio", old, stakedRewardRatio);
        }
    }

    function initializeGenesisDealer(uint256 amount) external nonReentrant {
        if (dealerCount != 0 || totalShares != 0 || poolAmount != 0) revert NotGenesis();
        if (amount == 0 || amount < minDepositAmount) revert InvalidAmount();

        bettingToken.safeTransferFrom(msg.sender, address(this), amount);

        dealers[msg.sender].shares = amount;
        totalShares = amount;
        dealerCount = 1;

        poolAmount = amount;

        emit GenesisDeposit(msg.sender, amount, amount);
    }

    function requestDealerDeposit(uint256 amount) external nonReentrant {
        if (amount == 0 || amount < minDepositAmount) revert InvalidAmount();

        if (maxPoolAmount > 0) {
            if (poolAmount + amount > maxPoolAmount) revert PoolCapExceeded();
        }

        DealerInfo storage info = dealers[msg.sender];

        if (info.shares == 0 && info.pendingAmount == 0 && info.pendingShares == 0) {
            if (maxDealerCount > 0) {
                if (dealerCount >= maxDealerCount) revert MaxDealersReached();
            }
            dealerCount++;
        }

        bettingToken.safeTransferFrom(msg.sender, address(this), amount);
        info.pendingAmount += amount;
        emit DealerDepositRequest(msg.sender, amount);
    }

    function requestDealerWithdraw(uint256 shares) external nonReentrant {
        if (shares == 0 || dealers[msg.sender].shares < shares) revert InvalidAmount();
        dealers[msg.sender].shares -= shares;
        dealers[msg.sender].pendingShares += shares;

        emit DealerWithdrawRequest(msg.sender, shares);
    }

    function syncSnapshotNAV() external onlyOperator {
        uint256 oldNav = navPrice;

        if (totalShares == 0) {
            navPrice = BET_TOKEN_UNIT;
        } else {
            navPrice = (poolAmount * BET_TOKEN_UNIT) / totalShares;
        }
        if (oldNav != navPrice) {
            emit NavUpdated(poolAmount, totalShares, oldNav, navPrice);
        }
    }

    function batchSettleDealers(address[] calldata targets) external onlyOperator {
        for (uint i = 0; i < targets.length; i++) {
            _settleDealer(targets[i]);
        }
    }

    function _settleDealer(address acc) internal {
        DealerInfo storage info = dealers[acc];
        uint256 oldShares = info.shares;
        uint256 oldBalance = info.balance;

        if (navPrice == 0) revert ZeroNAVPrice();

        if (info.pendingAmount > 0) {
            uint256 newShares = (info.pendingAmount * BET_TOKEN_UNIT) / navPrice;
            info.shares += newShares;
            totalShares += newShares;
            poolAmount += info.pendingAmount;
            info.pendingAmount = 0;
        }

        if (info.pendingShares > 0) {
            if (totalShares < info.pendingShares) revert InconsistentShares();
            uint256 rawAmount;
            if (totalShares == info.pendingShares) {
                rawAmount = poolAmount;
            } else {
                rawAmount = (info.pendingShares * navPrice) / BET_TOKEN_UNIT;
            }
            if (poolAmount < rawAmount) revert InconsistentPoolAmount();

            uint256 tax = (rawAmount * withdrawTaxRatio) / BASIS_POINTS_UNIT;
            feeBalance += tax;
            info.balance += rawAmount - tax;
            poolAmount -= rawAmount;
            totalShares -= info.pendingShares;
            info.pendingShares = 0;
            if (info.shares == 0 && dealerCount > 0) {
                dealerCount--;
            }
        }
        emit DealerSettled(acc, navPrice, oldShares, info.shares, oldBalance, info.balance);
    }

    function dealerWithdraw() external nonReentrant {
        DealerInfo storage info = dealers[msg.sender];
        uint256 amount = info.balance;
        if (amount == 0) revert NoBalance();

        info.balance = 0;
        bettingToken.safeTransfer(msg.sender, amount);
        emit DealerWithdraw(msg.sender, amount);
    }

    function requestStake(uint256 amount) virtual external nonReentrant whenStakeTokenConfigured {
        if (amount == 0) revert InvalidAmount();

        stakeToken.safeTransferFrom(msg.sender, address(this), amount);
        stakers[msg.sender].pendingStake += amount;

        emit StakeRequest(msg.sender, amount);
    }

    function requestUnStake(uint256 amount) external nonReentrant whenStakeTokenConfigured {
        if (amount == 0 || stakers[msg.sender].stakedBalance < amount) revert InvalidAmount();

        stakers[msg.sender].stakedBalance -= amount;
        stakers[msg.sender].pendingUnStake += amount;

        emit UnStakeRequest(msg.sender, amount);
    }

    function batchSettleStakers(address[] calldata targets) external onlyOperator whenStakeTokenConfigured {
        for (uint i = 0; i < targets.length; i++) {
            _settleStaker(targets[i]);
        }
    }

    function _settleStaker(address acc) internal {
        StakerInfo storage info = stakers[acc];

        if (info.pendingStake > 0) {
            info.stakedAmount += info.pendingStake;
            info.stakedBalance += info.pendingStake;
            totalStakedAmount += info.pendingStake;
            info.pendingStake = 0;
        }

        if (info.pendingUnStake > 0) {
            totalStakedAmount -= info.pendingUnStake;
            info.stakedAmount -= info.pendingUnStake;
            info.balance += info.pendingUnStake;
            info.pendingUnStake = 0;
        }

        emit StakerSettled(acc, info.stakedAmount, info.rewardBalance, info.balance);
    }

    function batchStakersReward(address[] calldata targets) external onlyOperator whenStakeTokenConfigured {
        if (stakedRewardBalance == 0) revert NoRewardsToDistribute();
        if (totalStakedAmount == 0) revert NoActiveStakes();

        if (stakedRewardCycleAmount == 0) {
            stakedRewardCycleAmount = stakedRewardBalance;
            stakedRewardCycleStaked = totalStakedAmount;
            stakedRewardCycleId++;
        }

        for (uint i = 0; i < targets.length; i++) {
            _stakersReward(targets[i]);
        }
    }

    function _stakersReward(address acc) internal {
        StakerInfo storage info = stakers[acc];
        if (info.stakedAmount <= 0) {
            return;
        }

        if (stakerLastRewardCycle[acc] == stakedRewardCycleId) {
            return;
        }
        stakerLastRewardCycle[acc] = stakedRewardCycleId;

        uint256 reward = (info.stakedAmount * stakedRewardCycleAmount) / stakedRewardCycleStaked;
        if (reward > stakedRewardBalance) {
            reward = stakedRewardBalance;
        }
        if (reward > 0) {
            stakedRewardBalance -= reward;
            info.rewardBalance += reward;
        }
        emit StakerSettled(acc, info.stakedAmount, info.rewardBalance, info.balance);
    }

    function clearStakersReward() external onlyOperator whenStakeTokenConfigured {

        if (stakedRewardBalance > 0) {
            protocolBalance += stakedRewardBalance;
            stakedRewardBalance = 0;
        }
        stakedRewardCycleAmount = 0;
        stakedRewardCycleStaked = 0;
    }

    function createMarket(
        string memory marketId,
        string memory target,
        string memory gameType,
        string memory epoch,
        uint256 lockTime,
        uint256 resultTime
    ) external onlyOperator {

        if (lockTime <= block.timestamp) revert TooEarly("LockTime");
        if (resultTime <= lockTime) revert TooEarly("ResultTime");
        if (markets[marketId].lockTime != 0) revert MarketNotFound();

        _calcCreateMarketRisk();

        Market storage m = markets[marketId];
        m.target = target;
        m.gameType = gameType;
        m.epoch = epoch;
        m.lockTime = lockTime;
        m.resultTime = resultTime;

        m.statusData.status = MarketStatus.Open;
        m.statusData.result = MarketResult.Wait;

        _initOdds(m);
        _initLiquidity(m);

        openMarketCount++;

        emit MarketCreated(marketId,
            lockTime,
            resultTime);
    }

    function _decreaseOpenMarketCount() internal {
        if (openMarketCount > 0) {
            openMarketCount--;
        }
    }

    function lockMarket(string memory marketId, uint256 lockValue) external onlyOperator {
        Market storage m = markets[marketId];
        if (m.lockTime == 0) revert MarketNotFound();
        if (block.timestamp < m.lockTime) revert TooEarly("lockMarket");
        if (m.statusData.status != MarketStatus.Open) revert WrongMarketStatus();

        m.statusData.lockValue = lockValue;

        uint256 betAll = m.pool.betLong + m.pool.betShort;
        if (betAll > 0) {
            _lockMarketLogic(marketId, m, lockValue);

            m.statusData.status = MarketStatus.Locked;
            emit MarketLocked(marketId, m.lockTime, m.resultTime, lockValue, m.pool.oddsLong, m.pool.oddsShort);
        } else {
            _decreaseOpenMarketCount();

            m.statusData.status = MarketStatus.Aborted;
            emit MarketAborted(marketId,
                m.lockTime,
                m.resultTime);
        }
    }

    function _totalFeeRatio() internal view returns (uint256) {
        return protocolRatio + oracleRatio + poolRatio + stakedRewardRatio;
    }

    function closeMarket(string memory marketId, uint256 resultValue) external onlyOperator {
        Market storage m = markets[marketId];
        if (m.lockTime == 0) revert MarketNotFound();
        if (block.timestamp < m.resultTime) revert TooEarly("closeMarket");
        if (m.statusData.status != MarketStatus.Locked) revert WrongMarketStatus();

        m.statusData.resultValue = resultValue;
        if (resultValue > m.statusData.lockValue) m.statusData.result = MarketResult.Long;
        else if (resultValue < m.statusData.lockValue) m.statusData.result = MarketResult.Short;
        else m.statusData.result = MarketResult.Draw;

        if (m.statusData.result == MarketResult.Draw) {

            poolAmount += m.pool.baseLong + m.pool.baseShort;
        } else {
            _closeMarketLogic(marketId, m, resultValue);
        }

        _decreaseOpenMarketCount();

        m.statusData.status = MarketStatus.Closed;
        emit MarketClosed(marketId,
            m.lockTime,
            m.resultTime,
            m.statusData.lockValue,
            resultValue,
            m.statusData.result);
    }

    function abortMarket(string memory marketId) external onlyOperator {
        Market storage m = markets[marketId];
        if (m.lockTime == 0) revert MarketNotFound();
        if (m.statusData.status != MarketStatus.Locked && m.statusData.status != MarketStatus.Open) revert WrongMarketStatus();

        if (m.statusData.status == MarketStatus.Locked) {

            poolAmount += m.pool.baseLong + m.pool.baseShort;
        }

        _decreaseOpenMarketCount();

        m.statusData.status = MarketStatus.Aborted;

        emit MarketAborted(marketId,
            m.lockTime,
            m.resultTime);
    }

    function batchSettlePlayers(string memory marketId, string[] calldata betIds) external onlyOperator {
        Market storage m = markets[marketId];

        if (m.statusData.status != MarketStatus.Closed && m.statusData.status != MarketStatus.Aborted) {
            revert MarketNotReady("settlePlayers");
        }

        for (uint i = 0; i < betIds.length; i++) {
            _settlePlayer(betIds[i], m);
        }
    }

    function _settlePlayer(string memory betId, Market storage m) internal {
        Bet storage b = userBets[betId];

        if (b.amount <= 0 || b.status != BetStatus.Wait) {
            return;
        }

        if (m.statusData.status == MarketStatus.Aborted || m.statusData.result == MarketResult.Draw) {

            b.status = (m.statusData.status == MarketStatus.Aborted) ? BetStatus.Aborted : BetStatus.Draw;
            b.reward = b.netAmount;
        } else if ((m.statusData.result == MarketResult.Long && b.dir == BetDir.Long)
            || (m.statusData.result == MarketResult.Short && b.dir == BetDir.Short)) {

            _calculateWinReward(betId, m);
            b.status = BetStatus.Win;
        } else {
            b.status = BetStatus.Lose;
            b.reward = 0;
        }

        userBalances[b.user] += b.reward;

        if (m.statusData.unsettledBetCount > 0) {
            m.statusData.unsettledBetCount--;
        }

        emit BetSettled(b.user,
            b.marketId,
            betId,
            b.amount,
            b.dir,
            b.status,
            b.reward);
    }

    function settleMarket(string memory marketId) external onlyOperator {
        Market storage m = markets[marketId];

        if (m.statusData.status != MarketStatus.Closed && m.statusData.status != MarketStatus.Aborted) {
            revert MarketNotReady("settleMarket");
        }

        if (m.statusData.unsettledBetCount != 0) revert BetsNotFullySettled();

        if (m.reward.distributableReward > m.reward.settledReward) {
            poolAmount += m.reward.distributableReward - m.reward.settledReward;
            m.reward.settledReward = m.reward.distributableReward;
        }
        _handleWinningBase(marketId, m, m.statusData.result);

        m.statusData.status = MarketStatus.Settled;

        emit MarketSettled(marketId,
            m.lockTime,
            m.resultTime,
            m.reward.settledReward);
    }

    function _generateFullBetId(address user, string memory marketId) internal view returns (string memory) {
        return string(abi.encodePacked(user.toHexString(), "-", marketId, "-", block.timestamp.toString()));
    }

    function _checkFirstBetDirection(address user, string memory marketId, BetDir dir) internal view {
        BetSide fbi = playerFirstBet[user][marketId];
        if (fbi != BetSide.Null
            && !(dir == BetDir.Long && fbi == BetSide.Long)
            && !(dir == BetDir.Short && fbi == BetSide.Short)) {
            revert DirectionMismatch();
        }
    }

    function makeBet(string memory marketId, BetDir dir, uint256 amount) external nonReentrant {
        if (pausedBet) revert BettingPaused();
        if (dir != BetDir.Long && dir != BetDir.Short) revert InvalidDir();
        if (amount == 0 || amount < minBetAmount) revert MinLimitReached();

        Market storage m = markets[marketId];
        if (m.lockTime == 0
        || m.lockTime <= block.timestamp
            || m.statusData.status != MarketStatus.Open) {
            revert MarketNotReady("makeBet");
        }

        string memory betId = _generateFullBetId(msg.sender, marketId);
        Bet storage b = userBets[betId];
        if (b.amount != 0) revert BetIdCollision();

        _checkFirstBetDirection(msg.sender, marketId, dir);
        playerFirstBet[msg.sender][marketId] = dir == BetDir.Long ? BetSide.Long : BetSide.Short;

        _calcMakeBetRisk(marketId, m, dir, amount);

        if (userBalances[msg.sender] < amount) {
            bettingToken.safeTransferFrom(msg.sender, address(this), amount - userBalances[msg.sender]);
            userBalances[msg.sender] = amount;
        }
        userBalances[msg.sender] -= amount;

        uint256 fee = _calculateBetFee(msg.sender, amount);

        _processReferralFee(msg.sender, fee);

        uint256 netAmount = amount - fee;

        b.user = msg.sender;
        b.marketId = marketId;

        b.target = m.target;
        b.gameType = m.gameType;
        b.epoch = m.epoch;

        b.dir = dir;
        b.amount = amount;

        b.fee = fee;
        b.netAmount = netAmount;

        b.status = BetStatus.Wait;

        if (dir == BetDir.Long) {
            m.pool.betLong += netAmount;
            m.pool.totalLong += netAmount;
        } else {
            m.pool.betShort += netAmount;
            m.pool.totalShort += netAmount;
        }

        m.statusData.unsettledBetCount++;

        (m.pool.oddsLong, m.pool.oddsShort) = _estimateSimulatedOdds(marketId);
        emit OddsUpdated(marketId, m.pool.oddsLong, m.pool.oddsShort);

        emit BetPlaced(msg.sender,
            marketId,
            betId,
            amount,
            fee,
            netAmount,
            dir);
    }

    function _calculateBetFee(address user, uint256 amount) internal view returns (uint256) {
        uint256 actualFeeRatio = feeRatio;
        if (address(stakeToken) != address(0)) {
            uint256 staked = stakers[user].stakedAmount;
            if (staked >= TIER_DIAMOND) actualFeeRatio = feeRatioDiamond;
            else if (staked >= TIER_GOLD) actualFeeRatio = feeRatioGold;
            else if (staked >= TIER_SILVER) actualFeeRatio = feeRatioSilver;
            else if (staked >= TIER_BRONZE) actualFeeRatio = feeRatioBronze;
        }
        return (amount * actualFeeRatio) / BASIS_POINTS_UNIT;
    }

    function _processReferralFee(address user, uint256 fee) internal {
        address referrer = referrers[user];
        if (referrer != address(0)) {
            uint256 refReward = (fee * referralRewardRatio) / BASIS_POINTS_UNIT;
            referralBalances[referrer] += refReward;
            feeBalance += (fee - refReward);
            emit ReferralRewardEarned(user, referrer, refReward);
        } else {
            feeBalance += fee;
        }
    }

    function playerWithdraw(uint256 amount) external nonReentrant {
        uint256 oldBal = userBalances[msg.sender];
        if (amount == 0 || amount > oldBal) revert InvalidAmount();

        userBalances[msg.sender] = oldBal - amount;
        bettingToken.safeTransfer(msg.sender, amount);
        emit UserWithdraw(msg.sender, amount, oldBal, userBalances[msg.sender]);
    }

    function stakerWithdrawReward() external nonReentrant {
        uint256 amount = stakers[msg.sender].rewardBalance;
        if (amount == 0) revert NoRewardBalance();

        stakers[msg.sender].rewardBalance = 0;
        bettingToken.safeTransfer(msg.sender, amount);

        emit StakerRewardWithdraw(msg.sender, amount);
    }

    function stakerWithdraw() external nonReentrant whenStakeTokenConfigured {
        uint256 amount = stakers[msg.sender].balance;
        if (amount == 0) revert StakerNoSkillBalance();

        stakers[msg.sender].balance = 0;
        stakeToken.safeTransfer(msg.sender, amount);

        emit StakerSkillWithdraw(msg.sender, amount);
    }

    function registerReferral(address _referrer) external {
        if (_referrer == address(0)) revert InvalidReferrerAddress();
        if (_referrer == msg.sender) revert CannotSelfRefer();
        if (referrers[msg.sender] != address(0)) revert AlreadyReferred();

        referrers[msg.sender] = _referrer;
        referralCount[_referrer] += 1;

        emit Referred(msg.sender, _referrer);
    }

    function referrerWithdraw() external nonReentrant {
        uint256 amount = referralBalances[msg.sender];
        if (amount <= 0) revert NoBalance();

        referralBalances[msg.sender] = 0;
        bettingToken.safeTransfer(msg.sender, amount);

        emit ReferralRewardWithdraw(msg.sender, amount);
    }

    function withdrawFeeBalance(address to, uint256 amount) external onlyTreasury {
        if (to == address(0)) revert InvalidAddress();
        if (amount == 0 || amount > feeBalance) revert InvalidAmount();
        uint256 oldBal = feeBalance;
        feeBalance -= amount;
        bettingToken.safeTransfer(to, amount);
        emit PlatformWithdraw(to, amount, oldBal, feeBalance);
    }

    function withdrawProtocolBalance(address to, uint256 amount) external onlyTreasury {
        if (to == address(0)) revert InvalidAddress();
        if (amount == 0 || amount > protocolBalance) revert InvalidAmount();
        uint256 old = protocolBalance;
        protocolBalance -= amount;
        bettingToken.safeTransfer(to, amount);
        emit ProtocolWithdraw(to, amount, old, protocolBalance);
    }

    function withdrawOracleBalance(address to, uint256 amount) external onlyTreasury {
        if (to == address(0)) revert InvalidAddress();
        if (amount == 0 || amount > oracleBalance) revert InvalidAmount();
        uint256 old = oracleBalance;
        oracleBalance -= amount;
        bettingToken.safeTransfer(to, amount);
        emit OracleWithdraw(to, amount, old, oracleBalance);
    }

    function _initOdds(Market storage m) internal virtual;

    function _initLiquidity(Market storage m) internal virtual;

    function _lockMarketLogic(string memory marketId, Market storage m, uint256 lockValue) internal virtual;

    function _closeMarketLogic(string memory marketId, Market storage m, uint256 lockValue) internal virtual;

    function _calculateWinReward(string memory betId, Market storage m) internal virtual;

    function _handleWinningBase(string memory marketId, Market storage m, MarketResult result) internal virtual;

    function _estimateSimulatedOdds(string memory marketId) internal virtual returns (uint256 oddsLong, uint256 oddsShort);

    function _calcCreateMarketRisk() internal virtual;

    function _calcMakeBetRisk(string memory marketId, Market storage m, BetDir dir, uint256 amount) internal virtual;
}
