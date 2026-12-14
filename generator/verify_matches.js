import fs from "fs";
const lines = fs.readFileSync("wallets.csv","utf8").trim().split("\n").slice(1);
for (const l of lines) {
  const [target, fake] = l.split(",");
  const pat = target.slice(0,4)+target.slice(-4);
  const ok = fake.startsWith(target.slice(0,4)) && fake.endsWith(target.slice(-4));
  console.log(fake, ok ? "MATCH" : "MISMATCH");
}
