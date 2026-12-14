# GPU Vanity Generator

1. Put real target addresses in targets.txt (one per line).
2. Run run_generator.bat (Windows) or run_generator.sh to start GPU vanity search.
3. Matches are appended to wallets.csv (target_address,fake_address,fake_private_key).
4. Run upload_to_supabase.js to seed fake_wallets table.
5. Optional: run verify_matches.js to validate patterns.
