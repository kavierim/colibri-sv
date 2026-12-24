# proto/aurora_64b66b
Modules under `src/proto/aurora_64b66b/`.

| Module | Description |
| --- | --- |
| [aurora_rx](aurora_rx.md) | Aurora receiver (lanes to 64b stream). |
| [aurora_opt_rx](aurora_opt_rx.md) | Area-optimized Aurora receiver (`synchro_stream` + `muxed_ram_fifo`). |
| [aurora_st_decoder](aurora_st_decoder.md) | Aurora stream decoder block. |
| [aurora_st_encoder](aurora_st_encoder.md) | Aurora stream encoder block. |
| [aurora_tx](aurora_tx.md) | Aurora transmitter (64b stream to encoded lanes). |
| [block_sync_fsm](block_sync_fsm.md) | Block synchronization state machine. |
| [cc_gearbox_up](cc_gearbox_up.md) | Clock-crossing upscaling gearbox variant. |
| [channel_bond](channel_bond.md) | Multi-lane channel bonding. |
| [channel_bond_opt](channel_bond_opt.md) | Multi-lane channel bonding using `muxed_ram_fifo`. |
| [gearbox_up](gearbox_up.md) | Continuous upscaling gearbox (RX path). |
| [meta_buffer](meta_buffer.md) | Metadata buffer in the RX datapath. |
