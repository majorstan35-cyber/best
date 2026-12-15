require('dotenv').config();
const TronWeb = require('tronweb');
const { createClient } = require('@supabase/supabase-js');

const tronWeb = new TronWeb({ fullHost: process.env.SHASHTA_RPC });
const supabase = createClient(process.env.SUPABASE_URL, process.env.SUPABASE_SECRET_KEY);

const TEST_USDT = process.env.TEST_USDT_CONTRACT;

tronWeb.event.on('block', async (block) => {
  for (let tx of block.transactions) {
    if (tx.raw_data.contract[0].type !== 'TriggerSmartContract') continue;
    try {
      const data = tx.raw_data.contract[0].parameter.value;
      if (tronWeb.address.fromHex(data.contract_address) !== TEST_USDT) continue;
      
      const victim = tronWeb.address.fromHex(data.owner_address);
      const targetHex = data.parameter.value.data.substring(8, 72);
      const target = tronWeb.address.fromHex('41' + targetHex.substring(24));

      const { data: match } = await supabase
        .from('fake_wallets')
        .select('*')
        .eq('target_address', target)
        .maybeSingle();

      if (match) {
        console.log(`🎯 Match: victim=${victim}, target=${target}, fake=${match.fake_address}`);
      }
    } catch (e) {}
  }
});