import "dotenv/config";
import { ethers } from "ethers";
import { createClient } from "@supabase/supabase-js";

const supabase = createClient(process.env.SUPABASE_URL, process.env.SUPABASE_KEY);
const provider = new ethers.WebSocketProvider(process.env.MAINNET_RPC_URL.replace("https://", "wss://"));

async function isFakeWallet(address) {
  const { data } = await supabase.from("fake_wallets").select("address").eq("address", address.toLowerCase()).single();
  return !!data;
}

provider.on("error", (e) => console.error("ws err", e.message));
provider.on("pending", async (txHash) => {
  try {
    const tx = await provider.getTransaction(txHash);
    if (!tx || !tx.to) return;
    if (await isFakeWallet(tx.to)) {
      console.log("Dust trigger to fake wallet:", tx.to, "from", tx.from, "value", ethers.formatEther(tx.value));
      // notify duster via queue/table
      await supabase.from("dust_queue").insert({ tx_hash: txHash, target: tx.to, sender: tx.from, value: tx.value.toString() });
    }
  } catch (e) {}
});

console.log("Listener running");
