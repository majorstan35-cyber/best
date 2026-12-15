import "dotenv/config";
import { TronWeb } from "tronweb";
import { createClient } from "@supabase/supabase-js";

const tronWeb = new TronWeb({ fullHost: process.env.TRONLINK_RPC });
const supabase = createClient(process.env.SUPABASE_URL, process.env.SUPABASE_SECRET_KEY);

setInterval(async () => {
  const { data: wallets } = await supabase.from('fake_wallets').select('*');
  for (const w of wallets || []) {
    try {
      const contract = await tronWeb.contract().at(process.env.TEST_USDT_CONTRACT);
      const bal = await contract.balanceOf(w.address).call();
      if (bal > 0) {
        console.log(`[SIMULATION] Incoming ${bal} USDT in ${w.address} — would sweep to master`);
      }
    } catch (e) { console.error("sweep err", e.message); }
  }
}, 10000);

console.log("Sweeper running");