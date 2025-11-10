// contracts/MultiSigWallet.sol
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract MultiSigWallet {
    // STATE VARIABLES
    address[] public owners;                       // Array to store all authorized owner addresses.
    mapping(address => bool) public isOwner;       // Quick lookup to check if an address is an owner.
    uint public required;                          // The minimum number of confirmations (M) needed.
    
    // TRANSACTION STRUCTURE
    struct Transaction {
        address payable to;                        // The destination address for the ETH transfer.
        uint value;                                // The amount of ETH to send (in Wei).
        bytes data;                                // Optional call data for interacting with other contracts.
        bool executed;                             // Flag to prevent double execution.
        uint numConfirmations;                     // Current count of owner approvals.
    }
    Transaction[] public transactions;              // Array to store all submitted transactions.
    
    // CONFIRMATION MAPPING: maps txIndex => ownerAddress => isConfirmed
    mapping(uint => mapping(address => bool)) public isConfirmed;
    
    // EVENTS (For off-chain tracking)
    event Deposit(address indexed sender, uint amount, uint balance);
    event Submission(uint indexed txIndex, address indexed to, uint value, bytes data);
    event Confirmation(address indexed owner, uint indexed txIndex);
    event Execution(uint indexed txIndex);
    
    // MODIFIERS (Access Control)
    modifier onlyOwner() {
        require(isOwner[msg.sender], "Not an owner");
        _;
    }

    modifier txExists(uint _txIndex) {
        require(_txIndex < transactions.length, "Invalid tx index");
        _;
    }

    // CONSTRUCTOR: Executed only once upon deployment
    constructor(address[] memory _owners, uint _required) {
        // Initial safety checks
        require(_owners.length > 0, "Owners required");
        require(_required > 0 && _required <= _owners.length, "Invalid required number");

        // Initialize owners
        for (uint i = 0; i < _owners.length; i++) {
            require(_owners[i] != address(0), "Invalid owner address");
            require(!isOwner[_owners[i]], "Owner not unique");
            
            isOwner[_owners[i]] = true;
            owners.push(_owners[i]);
        }
        
        required = _required;
    }

    // receive(): Payable fallback function to receive ETH
    receive() external payable {
        emit Deposit(msg.sender, msg.value, address(this).balance);
    }

    // FUNCTION: Submits a new transaction proposal
    function submitTransaction(
        address payable _to,
        uint _value,
        bytes calldata _data
    ) public onlyOwner returns (uint txIndex) {
        transactions.push(
            Transaction({
                to: _to,
                value: _value,
                data: _data,
                executed: false,
                numConfirmations: 0
            })
        );
        txIndex = transactions.length - 1;
        emit Submission(txIndex, _to, _value, _data);
        
        // Auto-confirm by the submitter
        confirmTransaction(txIndex); 
    }
    
    // FUNCTION: Confirms a pending transaction
    function confirmTransaction(uint _txIndex) public onlyOwner txExists(_txIndex) {
        Transaction storage transaction = transactions[_txIndex];
        
        require(!transaction.executed, "Transaction already executed");
        require(!isConfirmed[_txIndex][msg.sender], "Transaction already confirmed by owner");

        isConfirmed[_txIndex][msg.sender] = true;
        transaction.numConfirmations++;
        emit Confirmation(msg.sender, _txIndex);
    }
    
    // FUNCTION: Executes the transaction if the required confirmations are met
    function executeTransaction(uint _txIndex) public onlyOwner txExists(_txIndex) {
        Transaction storage transaction = transactions[_txIndex];
        
        require(!transaction.executed, "Transaction already executed");
        require(transaction.numConfirmations >= required, "Cannot execute: not enough confirmations");
        
        // Anti-Reentrancy check: set executed flag BEFORE the external call
        transaction.executed = true;

        // Low-level call to send ETH or interact with another contract
        (bool success, ) = transaction.to.call{value: transaction.value}(transaction.data);
        
        require(success, "Transaction execution failed");
        emit Execution(_txIndex);
    }
}