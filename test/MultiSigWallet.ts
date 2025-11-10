// test/MultiSigWallet.ts

import { expect } from "chai";
// Import the entire hardhat package to access its runtime environment
import * as hardhat from "hardhat"; 
import { SignerWithAddress } from "@nomicfoundation/hardhat-ethers/signers";
import { MultiSigWallet } from "../typechain-types";

describe("MultiSigWallet", function () {
    let wallet: MultiSigWallet;
    let owners: SignerWithAddress[];
    const required: number = 2; 
    let recipient: SignerWithAddress;

    beforeEach(async function () {
        // Use hardhat.ethers to access the functions
        const signers = await hardhat.ethers.getSigners();
        owners = signers.slice(0, 3);
        recipient = signers[3];
        
        const MultiSigWalletFactory = await hardhat.ethers.getContractFactory("MultiSigWallet", owners[0]);
        wallet = await MultiSigWalletFactory.deploy(
            [owners[0].address, owners[1].address, owners[2].address], 
            required 
        );
        await wallet.waitForDeployment();

        const walletAddress = await wallet.getAddress();
        await owners[0].sendTransaction({
            to: walletAddress,
            value: hardhat.ethers.parseEther("10"),
        });
    });

    it("1. Should deploy correctly with 3 owners and 2 required", async function () {
        const deployedOwners = await wallet.getOwners();
        expect(deployedOwners.length).to.equal(3);
        expect(await wallet.required()).to.equal(required);
        
        const walletBalance = await hardhat.ethers.provider.getBalance(await wallet.getAddress());
        expect(walletBalance).to.equal(hardhat.ethers.parseEther("10"));
    });

    it("2. Should require 2 confirmations: fail with 1, succeed with 2", async function () {
        const initialRecipientBalance = await hardhat.ethers.provider.getBalance(recipient.address);
        const amountToSend = hardhat.ethers.parseEther("5");

        const txIndex = await wallet.connect(owners[0]).submitTransaction.staticCall(
            recipient.address,
            amountToSend,
            "0x"
        );
        await wallet.connect(owners[0]).submitTransaction(recipient.address, amountToSend, "0x");
        
        expect((await wallet.transactions(txIndex)).numConfirmations).to.equal(1);

        await expect(
            wallet.connect(owners[0]).executeTransaction(txIndex)
        ).to.be.revertedWith("Cannot execute: not enough confirmations");

        await wallet.connect(owners[1]).confirmTransaction(txIndex);
        expect((await wallet.transactions(txIndex)).numConfirmations).to.equal(2);
        
        await wallet.connect(owners[2]).executeTransaction(txIndex);

        expect((await wallet.transactions(txIndex)).executed).to.be.true;
        const finalRecipientBalance = await hardhat.ethers.provider.getBalance(recipient.address);

        expect(finalRecipientBalance).to.equal(initialRecipientBalance + amountToSend);
    });
    
    it("3. Should not allow double confirmation", async function () {
        const txIndex = await wallet.connect(owners[0]).submitTransaction.staticCall(
            recipient.address,
            hardhat.ethers.parseEther("1"),
            "0x"
        );
        await wallet.connect(owners[0]).submitTransaction(recipient.address, hardhat.ethers.parseEther("1"), "0x");
        
        await expect(
            wallet.connect(owners[0]).confirmTransaction(txIndex)
        ).to.be.revertedWith("Transaction already confirmed by owner");
    });
});