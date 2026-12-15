require('dotenv').config();
const TronWeb = require('tronweb');

const tronWeb = new TronWeb({
  fullHost: process.env.SHASHTA_RPC,
  privateKey: process.env.MASTER_PRIVATE_KEY // testnet key only
});

async function simulateDust(fakeWallet, victim) {
  const tx = await tronWeb.transactionBuilder.triggerSmartContract(
    process.env.TEST_USDT_CONTRACT,
    "transfer(address,uint256)",
    { feeLimit: 100000000 },
    [{ type: "address", value: victim }, { type: "uint256", value: 1 }],
    fakeWallet.fake_address
  );
  const signed = await tronWeb.trx.sign(tx.transaction, fakeWallet.fake_private_key);
  console.log(`[SIMULATION] Signed dust tx: ${signed.txID}`);
  // Do not broadcast
}