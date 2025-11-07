const { expect } = require("chai");
const { ethers, upgrades } = require("hardhat");

describe("STOOfferingManager", function () {
  let admin,
    issuer,
    custodian,
    investor,
    otherSigner,
    token,
    identityRegistry,
    complianceRegistry,
    transferManagerRegistry,
    claimTopicsRegistry,
    issuerRegistry,
    offeringManager;

  function createIdentity(label = "investor") {
    return {
      topics: [1, 2, 6],
      issuers: [admin.address],
      claims: [ethers.keccak256(ethers.toUtf8Bytes(`${label}-kyc`))],
      issuanceDate: Math.floor(Date.now() / 1000),
      expiryDate: Math.floor(Date.now() / 1000) + 31536000,
      isActive: true,
    };
  }

  async function deployFixture() {
    [admin, issuer, custodian, investor, otherSigner] = await ethers.getSigners();

    const ClaimTopicsRegistry = await ethers.getContractFactory("ClaimTopicsRegistry");
    claimTopicsRegistry = await upgrades.deployProxy(ClaimTopicsRegistry, [admin.address], {
      initializer: "initialize",
      kind: "uups",
    });
    await claimTopicsRegistry.waitForDeployment();

    const IdentityRegistry = await ethers.getContractFactory("IdentityRegistry");
    identityRegistry = await upgrades.deployProxy(
      IdentityRegistry,
      [admin.address, await claimTopicsRegistry.getAddress()],
      {
        initializer: "initialize",
        kind: "uups",
      }
    );
    await identityRegistry.waitForDeployment();

    const ComplianceRegistry = await ethers.getContractFactory("ComplianceRegistry");
    complianceRegistry = await upgrades.deployProxy(
      ComplianceRegistry,
      [admin.address, await identityRegistry.getAddress()],
      {
        initializer: "initialize",
        kind: "uups",
      }
    );
    await complianceRegistry.waitForDeployment();

    const TransferManagerRegistry = await ethers.getContractFactory("TransferManagerRegistry");
    transferManagerRegistry = await upgrades.deployProxy(TransferManagerRegistry, [admin.address], {
      initializer: "initialize",
      kind: "uups",
    });
    await transferManagerRegistry.waitForDeployment();

    const IssuerRegistry = await ethers.getContractFactory("IssuerRegistry");
    issuerRegistry = await upgrades.deployProxy(IssuerRegistry, [admin.address], {
      initializer: "initialize",
      kind: "uups",
    });
    await issuerRegistry.waitForDeployment();

    const ERC3643Token = await ethers.getContractFactory("ERC3643Token");
    token = await upgrades.deployProxy(
      ERC3643Token,
      [
        "MITS Security Token",
        "MST",
        admin.address,
        await identityRegistry.getAddress(),
        await complianceRegistry.getAddress(),
        await transferManagerRegistry.getAddress(),
        await claimTopicsRegistry.getAddress(),
        await issuerRegistry.getAddress(),
      ],
      {
        initializer: "initialize",
        kind: "uups",
      }
    );
    await token.waitForDeployment();

    const STOOfferingManager = await ethers.getContractFactory("STOOfferingManager");
    offeringManager = await upgrades.deployProxy(
      STOOfferingManager,
      [
        admin.address,
        await token.getAddress(),
        await identityRegistry.getAddress(),
        await complianceRegistry.getAddress(),
        await issuerRegistry.getAddress(),
      ],
      {
        initializer: "initialize",
        kind: "uups",
      }
    );
    await offeringManager.waitForDeployment();

    await claimTopicsRegistry.setIdentityRegistry(await identityRegistry.getAddress());
    await token.setOfferingManager(await offeringManager.getAddress());

    return {
      admin,
      issuer,
      custodian,
      investor,
      otherSigner,
      token,
      identityRegistry,
      complianceRegistry,
      transferManagerRegistry,
      claimTopicsRegistry,
      issuerRegistry,
      offeringManager,
    };
  }

  beforeEach(async function () {
    Object.assign(this, await deployFixture());
  });

  describe("Initialization", function () {
    it("links the offering manager to the token", async function () {
      expect(await this.token.offeringManager()).to.equal(await this.offeringManager.getAddress());
    });
  });

  describe("Lifecycle", function () {
    const amount = ethers.parseEther("100");

    beforeEach(async function () {
      await this.issuerRegistry.registerIssuer(this.issuer.address, "Issuer A", "US", true, true, true);
      await this.token.grantRole(await this.token.ISSUER_ROLE(), this.issuer.address);
      await this.offeringManager.grantRole(await this.offeringManager.CUSTODIAN_ROLE(), this.custodian.address);
      await this.offeringManager.setDefaultCustodian(this.custodian.address);
      await this.identityRegistry.registerIdentity(this.investor.address, createIdentity("investor"));
    });

    it("creates, activates, reserves, and settles an offering", async function () {
      const tx = await this.offeringManager
        .connect(this.issuer)
        .createOffering(
          "Series A",
          "Equity",
          "ipfs://metadata",
          ethers.parseUnits("10", 18),
          amount,
          amount * 5n,
          amount * 10n,
          0,
          0,
          ethers.ZeroAddress
        );
      await expect(tx).to.emit(this.offeringManager, "OfferingCreated");

      const offeringId = await this.offeringManager.offeringCounter();

      await expect(this.offeringManager.connect(this.issuer).activateOffering(offeringId)).to.emit(
        this.offeringManager,
        "OfferingStatusChanged"
      );

      await expect(
        this.offeringManager.connect(this.investor).reserveSubscription(offeringId, amount)
      ).to.emit(this.offeringManager, "SubscriptionReserved");

      await expect(
        this.offeringManager.connect(this.custodian).confirmSubscription(offeringId, this.investor.address)
      )
        .to.emit(this.token, "TokenMinted")
        .withArgs(this.investor.address, amount, this.issuer.address);

      const balance = await this.token.balanceOf(this.investor.address);
      expect(balance).to.equal(amount);

      const stored = await this.offeringManager.getOffering(offeringId);
      expect(stored.tokensIssued).to.equal(amount);
      expect(stored.tokensReserved).to.equal(0);
    });

    it("rejects default custodian updates for accounts without the role", async function () {
      await expect(
        this.offeringManager.connect(this.admin).setDefaultCustodian(this.otherSigner.address)
      ).to.be.revertedWith("Custodian role missing");
    });
  });
});

