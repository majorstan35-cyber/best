import "dotenv/config";
import { createClient } from "@supabase/supabase-js";
import fs from "fs";
const supabase = createClient(process.env.SUPABASE_URL, process.env.SUPABASE_KEY);
const lines = fs.readFileSync("wallets.csv","utf8").trim().split("\n").slice(1);
for (const l of lines) {
  const [target, fake, pk] = l.split(",");
  await supabase.from("fake_wallets").insert({ address: fake, private_key: pk, target_address: target });
}
console.log("uploaded", lines.length);
