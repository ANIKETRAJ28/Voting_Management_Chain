// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.30;

/**
 * @title VotingManager
 * @dev Manages creation and execution of decentralized elections.
 */
contract VotingManager {
    // Global election counter
    uint256 public electionId;
    // Fixed fee required to create an election
    uint256 public constant CREATION_FEE = 0.01 ether;
    // Election lifecycle stages
    enum Stage {
        Created,
        RegisterCandidates,
        RegisterVoters,
        Voting,
        Finalized
    }
    // Input struct for adding candidates
    struct CandidateInput {
        string name;
        address candidateAddress;
    }
    // Stored candidate structure
    struct Candidate {
        string name;
        address candidateAddress;
        uint256 votes;
    }
    // Main election structure
    struct Election {
        address host;
        string title;
        uint256 deadline;
        Stage stage;
        uint256 created_at;
        Candidate[] candidates;
        address[] voters;
        uint256 deposit;
        mapping(address => bool) isAllowed;
        mapping(address => bool) hasVoted;
    }

    /* -------------------- Events -------------------- */
    event ElectionCreated(uint256 indexed id, address indexed host, string title, Stage stage, uint256 deposit, uint256 created_at);
    event CandidatesAdded(uint256 indexed id);
    event VotersAdded(uint256 indexed id);
    event StageChanged(uint256 indexed id, address indexed host, Stage newStage);
    event VotingStarted(uint256 indexed id, address indexed host, uint256 deadline);
    event Voted(uint256 indexed id, address indexed voterAddress, address indexed candidateAddress);
    event Finalized(uint256 indexed id, address indexed host, uint256 payout);

    // Mapping of electionId → Election
    mapping(uint256 => Election) private elections;

    /* -------------------- Modifiers -------------------- */
    // Ensures only the election host can call certain functions
    modifier onlyHost(uint256 _id) {
        require(elections[_id].host == msg.sender, "Unauthorized, Only host can do this operation");
        _;
    }
    // Ensures the election exists
    modifier exists(uint256 _id) {
        require(_id > 0 && _id <= electionId, "Invalid election");
        _;
    }
    // Ensures the election is currently at the specified stage
    modifier isCurrentStage(uint256 _id, Stage _s) {
        Election storage e = elections[_id];
        require(e.stage == _s, "Cannot perform this action");
        _;
    }
    // Ensures the caller is an approved voter
    modifier isEligible(uint256 _id) {
        Election storage e = elections[_id];
        require(e.isAllowed[msg.sender], "Unauthorized, You are not eligible for voting in this election");
        _;
    }

    /* -------------------- Internal Helpers -------------------- */
    /**
     * @dev Changes the election stage and emits StageChanged.
     */
    function _changeElectionStage(uint256 _id, Stage _s) internal {
        Election storage e = elections[_id];
        e.stage = _s;
        emit StageChanged(_id, e.host, _s);
    }

    /* -------------------- Host Actions -------------------- */
    /**
     * @notice Moves election from RegisterVoters → Voting and sets deadline.
     * @dev Must be called by host at RegisterVoters stage.
     * @param _id Election ID
     * @param _deadline Timestamp after which voting is not allowed
     */
    function changeElectionToVotingStage(uint256 _id, uint256 _deadline) external exists(_id) onlyHost(_id) isCurrentStage(_id, Stage.RegisterVoters) returns (uint256) {
        require(_deadline > block.timestamp, "Invalid deadline, deadline must be in future");
        Election storage e = elections[_id];
        e.deadline = _deadline;
        _changeElectionStage(_id, Stage.Voting);
        emit VotingStarted(_id, e.host, e.deadline);
        return _id;
    }
    /**
     * @notice Moves election from Voting → Finalized and releases payout.
     * @dev Can only be executed after the voting deadline.
     * @param _id Election ID
     */
    function changeElectionToFinalizedStage(uint256 _id, uint256 _current_time) external exists(_id) onlyHost(_id) isCurrentStage(_id, Stage.Voting) returns (uint256) {
        Election storage e = elections[_id];
        require(e.deadline <= _current_time, "Cannot end the voting before deadline");
        uint256 payout = e.deposit;
        e.deposit = 0;
        _changeElectionStage(_id, Stage.Finalized);
        (bool sent, ) = payable(e.host).call{value: payout}("");
        require(sent, "Payout failed");
        emit Finalized(_id, e.host, payout);
        return _id;
    }
    /**
     * @notice Creates a new election and sets initial metadata.
     * @dev Requires exact CREATION_FEE payment.
     * @param _title Name of the election
     */
    function createElection(string memory _title, uint256 _current_time) external payable returns (uint256) {
        require(msg.value == CREATION_FEE, "Incorrection creation fee");
        require(bytes(_title).length > 0, "Title required");
        uint256 id = ++electionId;
        Election storage e = elections[id];
        e.host = msg.sender;
        e.title = _title;
        e.stage = Stage.Created;
        e.deposit = msg.value;
        e.created_at = _current_time;
        emit ElectionCreated(id, e.host, _title, e.stage, e.deposit, e.created_at);
        return id;
    }
    /**
     * @notice Adds candidates to an election.
     * @dev Only host can call during Created stage.
     * @param _id Election ID
     * @param _candidates Array of CandidateInput structs
     */
    function addCandidates(uint256 _id, CandidateInput[] calldata _candidates) external exists(_id) onlyHost(_id) isCurrentStage(_id, Stage.Created) returns (uint256) {
        require(_candidates.length > 0, "No candidates provided");
        Election storage e = elections[_id];
        for(uint256 i = 0 ; i < _candidates.length ; i++) {
            require(_candidates[i].candidateAddress != address(0), "Invalid candidate address");
        }
        for(uint256 i = 0 ; i < _candidates.length ; i++) {
            e.candidates.push(
                Candidate({
                    name: _candidates[i].name,
                    candidateAddress: _candidates[i].candidateAddress,
                    votes: 0
                })
            );
        }
        _changeElectionStage(_id, Stage.RegisterCandidates);
        emit CandidatesAdded(_id);
        return _id;
    }
    /**
     * @notice Adds voters to the election and whitelists them.
     * @dev Only host can call during RegisterCandidates stage.
     * @param _id Election ID
     * @param _voters Array of voter addresses
     */
    function addVoters(uint256 _id, address[] calldata _voters) external exists(_id) onlyHost(_id) isCurrentStage(_id, Stage.RegisterCandidates) returns (uint256) {
        require(_voters.length > 0, "No voters provided");
        for(uint256 i = 0 ; i < _voters.length ; i++) {
            require(_voters[i] != address(0), "Invalid voter address");
        }
        Election storage e = elections[_id];
        for(uint256 i = 0 ; i < _voters.length ; i++) {
            require(_voters[i] != e.host, "Host cannot be a voter");
        }
        for(uint256 i = 0 ; i < _voters.length ; i++) {
            for(uint256 j = 0 ; j < e.candidates.length ; j++) {
                require(_voters[i] != e.candidates[j].candidateAddress, "Candidate cannot be a voter");
            }
        }
        for(uint256 i = 0 ; i < _voters.length ; i++) {
            if (!e.isAllowed[_voters[i]]) {
                e.isAllowed[_voters[i]] = true;
                e.hasVoted[_voters[i]] = false;
                e.voters.push(_voters[i]);
            }
        }
        _changeElectionStage(_id, Stage.RegisterVoters);
        emit VotersAdded(_id);
        return _id;
    }
    /**
     * @notice Allows an eligible voter to cast their vote.
     * @dev Can only vote during Voting stage before deadline.
     * @param _id Election ID
     * @param _candidateAddress Address of candidate to vote for
     */
    function vote(uint256 _id, address _candidateAddress) external exists(_id) isCurrentStage(_id, Stage.Voting) isEligible(_id) returns (uint256) {
        Election storage e = elections[_id];
        require(block.timestamp < e.deadline, "Election deadline reached, contact the host to end the election");
        require(!e.hasVoted[msg.sender], "Already voted");
        uint256 idx = type(uint256).max;
        for(uint256 i = 0 ; i < e.candidates.length ; i++) {
            if(e.candidates[i].candidateAddress == _candidateAddress) {
                idx = i;
                break;
            }
        }
        require(idx != type(uint256).max, "Candidate does not exist");
        e.candidates[idx].votes += 1;
        e.hasVoted[msg.sender] = true;
        emit Voted(_id, msg.sender, _candidateAddress);
        return _id;
    }
    /**
     * @notice Returns all candidates for an election.
     * @param _id Election ID
     */
    function getCandidates(uint256 _id) external view exists(_id) returns(Candidate[] memory) {
        Election storage e = elections[_id];
        Candidate[] memory c = new Candidate[](e.candidates.length);
        for(uint i = 0 ; i < e.candidates.length ; i++) c[i] = e.candidates[i];
        return c;
    }
    /**
     * @notice Returns all voters for an election.
     * @param _id Election ID
     */
    function getVoters(uint256 _id) external view exists(_id) returns(address[] memory) {
        Election storage e = elections[_id];
        address[] memory v = new address[](e.voters.length);
        for(uint i = 0 ; i < e.voters.length ; i++) v[i] = e.voters[i];
        return v;
    }
    /**
     * @notice Returns total number of voters for an election.
     * @param _id Election ID
     */
    function getTotalVoters(uint256 _id) external view exists(_id) returns (uint256) {
        uint256 v = elections[_id].voters.length;
        return v;
    }
    /**
     * @notice Returns key metadata of an election.
     * @param _id Election ID
     */
    function getElectionMetaData(uint256 _id) external view exists(_id) returns (address, string memory, uint256, Stage, uint256) {
        Election storage e = elections[_id];
        return (
            e.host,
            e.title,
            e.deadline,
            e.stage,
            e.created_at
        );
    }
} 