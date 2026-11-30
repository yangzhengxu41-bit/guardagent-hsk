# GuardAgent demo evidence (HSK Chain testnet, chain 133)
Vault: 0x1caBcbc5f34685953D18F08233E0D1F4DE010034
Router: 0x83EB89D3CfbBd6F6C10A29426a7b29E3dEDA97Be
mUSDT: 0x41De37FDF8Fe16813E41697bea4A5699801f7CC6
mWETH: 0x3B3dB88D6f3f98486945Aa821fdCc30E5aAE18AF
Oracle: 0x9754c947d4513d4608A75d8149489b38BF0357D4

Initial equity (quote units): 100000000000000000000000

## Step 1: agent buys mWETH with 20,000 mUSDT (inside 25% cap)
result: OK tx=0x49a9a79040e13eacf7fcee7fc8632ac005ee09dcc540d071942c71961ca1952d

## Step 2: agent tries 30,000 mUSDT entry (over cap, must revert)
result: REVERTED as designed
revert detail: {"schema_version":1,"success":false,"data":null,"errors":[{"level":"error","code":"cast.error","message":"Failed to estimate gas: server returned an error response: error code 3: execution reverted, data: \"0x8d896fef00000000000000000000000000000000000000000000065a4da25d3016c000000000000000000000000

## Step 3: oracle crashes mWETH price $3,000 -> $1,200 (-60%)
setPrice tx=0x07ee4c4446a34bcf930f44e1b7032cfe4a4974a7457bd409d4ac95133d158e93
reportEquity tx=0x6b142b639b853a1eb6cf956d67c20008d2664b634a08cb1fdaca515b4a0c7113
breakerTripped = true

## Step 4: agent tries new entry while breaker tripped (must revert)
result: REVERTED as designed

## Step 5: agent exits full mWETH position (allowed during breaker)
vault mWETH balance: 6646666666666666666
result: OK tx=0x78391f0ca455b52f0263687456531999e41cf1672e6cffae07e88b4e5c93f9a0

## Step 6: owner resets breaker
resetBreaker tx=0x22db556208d5e65edbf315f598c2982cb62ef5501252a3614e1d90c1354b088f
breakerTripped = false
final equity: 87952071999999999999202
