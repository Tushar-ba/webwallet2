const { ethers, upgrades } = require("hardhat");

async function main() {
  const [deployer] = await ethers.getSigners();
  console.log(`Deployer: ${deployer.address}`);

  const ClaimTopicsRegistry = await ethers.getContractFactory("ClaimTopicsRegistry");
  const claimTopicsRegistry = await upgrades.deployProxy(ClaimTopicsRegistry, [deployer.address], {
    initializer: "initialize",
    kind: "uups",
  });
  await claimTopicsRegistry.waitForDeployment();
  const claimTopicsAddress = await claimTopicsRegistry.getAddress();
  console.log(`ClaimTopicsRegistry: ${claimTopicsAddress}`);

  const IdentityRegistry = await ethers.getContractFactory("IdentityRegistry");
  const identityRegistry = await upgrades.deployProxy(IdentityRegistry, [deployer.address, claimTopicsAddress], {
    initializer: "initialize",
    kind: "uups",
  });
  await identityRegistry.waitForDeployment();
  const identityAddress = await identityRegistry.getAddress();
  console.log(`IdentityRegistry: ${identityAddress}`);

  const ComplianceRegistry = await ethers.getContractFactory("ComplianceRegistry");
  const complianceRegistry = await upgrades.deployProxy(ComplianceRegistry, [deployer.address, identityAddress], {
    initializer: "initialize",
    kind: "uups",
  });
  await complianceRegistry.waitForDeployment();
  const complianceAddress = await complianceRegistry.getAddress();
  console.log(`ComplianceRegistry: ${complianceAddress}`);

  const TransferManagerRegistry = await ethers.getContractFactory("TransferManagerRegistry");
  const transferManagerRegistry = await upgrades.deployProxy(TransferManagerRegistry, [deployer.address], {
    initializer: "initialize",
    kind: "uups",
  });
  await transferManagerRegistry.waitForDeployment();
  const transferManagerAddress = await transferManagerRegistry.getAddress();
  console.log(`TransferManagerRegistry: ${transferManagerAddress}`);

  const IssuerRegistry = await ethers.getContractFactory("IssuerRegistry");
  const issuerRegistry = await upgrades.deployProxy(IssuerRegistry, [deployer.address], {
    initializer: "initialize",
    kind: "uups",
  });
  await issuerRegistry.waitForDeployment();
  const issuerAddress = await issuerRegistry.getAddress();
  console.log(`IssuerRegistry: ${issuerAddress}`);

  const ERC3643Token = await ethers.getContractFactory("ERC3643Token");
  const token = await upgrades.deployProxy(
    ERC3643Token,
    [
      "MITS Security Token",
      "MST",
      deployer.address,
      identityAddress,
      complianceAddress,
      transferManagerAddress,
      claimTopicsAddress,
      issuerAddress,
    ],
    {
      initializer: "initialize",
      kind: "uups",
    }
  );
  await token.waitForDeployment();
  const tokenAddress = await token.getAddress();
  console.log(`ERC3643Token: ${tokenAddress}`);

  const STOOfferingManager = await ethers.getContractFactory("STOOfferingManager");
  const offeringManager = await upgrades.deployProxy(
    STOOfferingManager,
    [
      deployer.address,
      tokenAddress,
      identityAddress,
      complianceAddress,
      issuerAddress,
    ],
    {
      initializer: "initialize",
      kind: "uups",
    }
  );
  await offeringManager.waitForDeployment();
  const offeringManagerAddress = await offeringManager.getAddress();
  console.log(`STOOfferingManager: ${offeringManagerAddress}`);

  await token.setOfferingManager(offeringManagerAddress);
  await offeringManager.setDefaultCustodian(deployer.address);
  await claimTopicsRegistry.setIdentityRegistry(identityAddress);

  console.log("Deployment complete");
  console.log({
    token: tokenAddress,
    identityRegistry: identityAddress,
    complianceRegistry: complianceAddress,
    transferManagerRegistry: transferManagerAddress,
    claimTopicsRegistry: claimTopicsAddress,
    issuerRegistry: issuerAddress,
    stoOfferingManager: offeringManagerAddress,
  });
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});