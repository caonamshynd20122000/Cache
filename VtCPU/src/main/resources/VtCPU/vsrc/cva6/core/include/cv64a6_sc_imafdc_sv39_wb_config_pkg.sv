// Copyright 2021 Thales DIS design services SAS
//
// Licensed under the Solderpad Hardware Licence, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.0
// You may obtain a copy of the License at https://solderpad.org/licenses/
//
// Original Author: Jean-Roch COULON - Thales
//
// ============================================================================
// VT v2 (adapter-V2 / superscalar) — DEPTH-8 config (NrLoadBufEntries=8)
// [2026-07-06] Reconciled to depth-8: DcacheIdWidth 1->3, NrLoadBufEntries 2->8, matching the tile
// (nMSHRs=8) and adapter (DCACHE_TID_W=3). The DE-RISK / ldbuf=2 rationale in the block below is SUPERSEDED.
// ----------------------------------------------------------------------------
// Provenance: byte-for-byte copy of pulp-platform/cva6 @ rt/cva6s-rebased
//   (HEAD 22b9410) core/include/cv64a6_sc_imafdc_sv39_wb_config_pkg.sv,
//   with EXACTLY ONE vt delta applied:
//       CVA6ConfigCvxifEn : 1 -> 0   (see the block comment at the localparam)
//
// This is the v2 CORE delta for the de-risk step: CVA6S superscalar
// (SuperscalarEn=1, FUSE=1, BHTType=1, NrCommitPorts=2) keeping BOTH the
// adapter-critical seam invariants from v1:
//   - DCacheType = WB           -> cva6.sv gen_cache_wb (std_cache_subsystem),
//                                  the branch the vt D$-tap surgery
//                                  replaces with cache_subsystem.
//   - NrLoadBufEntries = 2      -> 2-deep rid-keyed LD port; the FROZEN v1
//                                  adapter's 2-deep rid LD shim (F-V3) applies
//                                  UNCHANGED. DcacheIdWidth = 1 = $clog2(2).
//
// The Rocket-side NonBlockingDCache for this step: WithL1DCacheNonblocking(2)
// (nMSHRs = 2), so effective outstanding loads = min(NrLoadBufEntries, nMSHRs)
// = 2 on both sides — minimal-delta bring-up. Deepen at the perf step
// (cv64a6_sc_imafdc_sv39_wb_mlp8_config_pkg.sv + WithL1DCacheNonblocking(8)).
//
// No RVF-assert backport is needed: rt/cva6s-rebased already removed
// !(SuperscalarEn && RVF) (config_pkg.sv:401 keeps only the RVZCMP assert).
// ============================================================================


package cva6_config_pkg;

  localparam CVA6ConfigXlen = 64;

  localparam CVA6ConfigRVF = 1;
  localparam CVA6ConfigF16En = 0;
  localparam CVA6ConfigF16AltEn = 0;
  localparam CVA6ConfigF8En = 0;
  localparam CVA6ConfigF8AltEn = 0;
  localparam CVA6ConfigFVecEn = 0;

  // VT DELTA (the v1 "D3 fix", carried into v2): NO CV-X-IF coprocessor is
  // attached in the vt SoC. With CvxifEn=1 the decoder routes an illegal
  // instruction to the (absent) CVXIF offload instead of raising ILLEGAL_INSTR
  // (decoder.sv gates ex.valid on !CvxifEn); the offload never resolves ->
  // illegal-instr trap livelock (rv64mi-p-illegal / rv64mi-p-csr HANG).
  // Safe with SuperscalarEn=1: EnableAccelerator = RVV only (build_config_pkg.sv:23),
  // so CvxifEn is independent of the !(SuperscalarEn && EnableAccelerator) assert
  // (cva6.sv:1856). Side effect: NrWbPorts 5->4 (build_config_pkg.sv:24) — benign.
  // Upstream cv64a6_sc_imafdc_sv39_wb sets this to 1; vt forces 0.
  localparam CVA6ConfigCvxifEn = 0;
  localparam CVA6ConfigCExtEn = 1;
  localparam CVA6ConfigZcbExtEn = 1;
  localparam CVA6ConfigZcmpExtEn = 0;
  localparam CVA6ConfigAExtEn = 1;
  localparam CVA6ConfigBExtEn = 1;
  localparam CVA6ConfigVExtEn = 0;
  localparam CVA6ConfigHExtEn = 0;
  localparam CVA6ConfigRVZiCond = 1;
  localparam CVA6ConfigSclicExtEn = 0;

  localparam CVA6ConfigAxiIdWidth = 4;
  localparam CVA6ConfigAxiAddrWidth = 64;
  localparam CVA6ConfigAxiDataWidth = 64;
  localparam CVA6ConfigFetchUserEn = 0;
  localparam CVA6ConfigFetchUserWidth = CVA6ConfigXlen;
  localparam CVA6ConfigDataUserEn = 0;
  localparam CVA6ConfigDataUserWidth = CVA6ConfigXlen;

  localparam CVA6ConfigIcacheByteSize = 16384;
  localparam CVA6ConfigIcacheSetAssoc = 4;
  localparam CVA6ConfigIcacheLineWidth = 128;
  localparam CVA6ConfigDcacheByteSize = 32768;
  localparam CVA6ConfigDcacheSetAssoc = 8;
  localparam CVA6ConfigDcacheLineWidth = 128;

  localparam CVA6ConfigDcacheFlushOnFence = 1'b1;
  localparam CVA6ConfigDcacheInvalidateOnFlush = 1'b0;

  localparam CVA6ConfigDcacheIdWidth = 3;   // depth-8 reconcile 2026-07-06 (was 1) = $clog2(NrLoadBufEntries=8); tracks adapter DCACHE_TID_W=3
  localparam CVA6ConfigMemTidWidth = 2;

  localparam CVA6ConfigWtDcacheWbufDepth = 8;

  localparam CVA6ConfigNrScoreboardEntries = 8;

  localparam CVA6ConfigNrLoadPipeRegs = 0;  // vt_perf K-2: 1->0, removes the WB delay FF (load-use crossing 5->4 with Rung A). fmax risk = why it defaults to 1.
  localparam CVA6ConfigNrStorePipeRegs = 0;
  localparam CVA6ConfigNrLoadBufEntries = 8;   // depth-8 reconcile 2026-07-06 (was 2); matches tile nMSHRs=8

  localparam CVA6ConfigRASDepth = 8;    // vt_perf H2: 2->8 (deeper call/return nesting)
  localparam CVA6ConfigBTBEntries = 128;  // vt_perf H2: 32->128 (more branch sites)
  localparam CVA6ConfigBHTEntries = 1024; // vt_perf H2: 128->1024 (less BHT aliasing)
  localparam CVA6ConfigBHTHist = 3;
  localparam CVA6ConfigBHTType = 1;

  localparam CVA6ConfigTvalEn = 1;
  localparam CVA6ConfigConformantTval = 1;

  localparam CVA6ConfigNrPMPEntries = 16;  // datbt11 (N6): spec enumerates {0,16,64}; 8 -> 16

  localparam CVA6ConfigPerfCounterEn = 1;

  localparam config_pkg::cache_type_t CVA6ConfigDcacheType = config_pkg::WB;

  localparam CVA6ConfigMmuPresent = 1;

  localparam CVA6ConfigRvfiTrace = 1;

  localparam config_pkg::cva6_user_cfg_t cva6_cfg = '{
      XLEN: unsigned'(CVA6ConfigXlen),
      VLEN: unsigned'(64),
      FpgaEn: bit'(0),  // for Xilinx and Altera
      FpgaAlteraEn: bit'(0),  // for Altera (only)
      TechnoCut: bit'(0),
      SuperscalarEn: bit'(1),
      NrCommitPorts: unsigned'(2),
      AxiAddrWidth: unsigned'(CVA6ConfigAxiAddrWidth),
      AxiDataWidth: unsigned'(CVA6ConfigAxiDataWidth),
      AxiIdWidth: unsigned'(CVA6ConfigAxiIdWidth),
      AxiUserWidth: unsigned'(CVA6ConfigDataUserWidth),
      MemTidWidth: unsigned'(CVA6ConfigMemTidWidth),
      NrLoadBufEntries: unsigned'(CVA6ConfigNrLoadBufEntries),
      RVF: bit'(CVA6ConfigRVF),
      RVD: bit'(CVA6ConfigRVF),
      XF16: bit'(CVA6ConfigF16En),
      XF16ALT: bit'(CVA6ConfigF16AltEn),
      XF8: bit'(CVA6ConfigF8En),
      XF8ALT: bit'(CVA6ConfigF8AltEn),
      RVA: bit'(CVA6ConfigAExtEn),
      RVB: bit'(CVA6ConfigBExtEn),
      ZKN: bit'(0),
      RVV: bit'(CVA6ConfigVExtEn),
      RVC: bit'(CVA6ConfigCExtEn),
      RVH: bit'(CVA6ConfigHExtEn),
      RVZCB: bit'(CVA6ConfigZcbExtEn),
      RVZCMP: bit'(CVA6ConfigZcmpExtEn),
      FUSE: bit'(1),
      XFVec: bit'(CVA6ConfigFVecEn),
      CvxifEn: bit'(CVA6ConfigCvxifEn),
      RVZiCond: bit'(CVA6ConfigRVZiCond),
      RVSCLIC: bit'(CVA6ConfigSclicExtEn),
      RVZicntr: bit'(1),
      RVZihpm: bit'(1),
      NrScoreboardEntries: unsigned'(CVA6ConfigNrScoreboardEntries),
      PerfCounterEn: bit'(CVA6ConfigPerfCounterEn),
      MmuPresent: bit'(CVA6ConfigMmuPresent),
      RVS: bit'(1),
      RVU: bit'(1),
      HaltAddress: 64'h800,
      ExceptionAddress: 64'h808,
      RASDepth: unsigned'(CVA6ConfigRASDepth),
      BTBEntries: unsigned'(CVA6ConfigBTBEntries),
      BHTEntries: unsigned'(CVA6ConfigBHTEntries),
      DmBaseAddress: 64'h0,
      TvalEn: bit'(CVA6ConfigTvalEn),
      ConformantTval: bit'(CVA6ConfigConformantTval),
      DirectVecOnly: bit'(0),
      NrPMPEntries: unsigned'(CVA6ConfigNrPMPEntries),
      PMPCfgRstVal: {64{64'h0}},
      PMPAddrRstVal: {64{64'h0}},
      PMPEntryReadOnly: 64'd0,
      PMPNapotEn: bit'(1),
      NOCType: config_pkg::NOC_TYPE_AXI4_ATOP,
      CLICNumInterruptSrc: unsigned'(256),
      NrNonIdempotentRules: unsigned'(2),
      NonIdempotentAddrBase: 1024'({64'b0, 64'b0}),
      NonIdempotentLength: 1024'({64'b0, 64'b0}),
      NrExecuteRegionRules: unsigned'(3),
      ExecuteRegionAddrBase: 1024'({64'h8000_0000, 64'h1_0000, 64'h0}),
      ExecuteRegionLength: 1024'({64'h40000000, 64'h10000, 64'h1000}),
      NrCachedRegionRules: unsigned'(1),
      CachedRegionAddrBase: 1024'({64'h8000_0000}),
      CachedRegionLength: 1024'({64'h40000000}),
      // P-15 / PMA strategy Layer 0: the data-side region table, GENERATED from the
      // TileLink diplomacy graph (VtCPU.VtPmaTableGen -> vt_pma_regions_pkg.sv, installed
      // by VtCPU/tools/sync-pma-table.sh). See
      // project-yasuo-v3/verification-v2/dv-bug-closure/PMA-STRATEGY.md section 4.1.
      //
      // This REPLACES the hand-authored VT_P15_DATA_PMA ifdef literal that used to sit
      // here. Two reasons the literal had to go, both hazards this campaign already paid
      // for: (1) it was DTS-derived by hand, so adding a device to the diplomacy graph
      // made it legal in silicon and illegal to the core with no build-time signal;
      // (2) it was gated on a define passed via EXTRA_SIM_PREPROC_DEFINES, a command-line
      // variable make cannot see, so one omitted define silently compiled the whole map
      // out and read as a false regression. The generated file is an Flist member with a
      // real mtime dependency, and there is no longer any compiled-out state to be in.
      //
      // Unchanged from the hand table, and still deliberate: the debug region at 0x0 is
      // LEGAL, because DmBaseAddress/HaltAddress/ExceptionAddress live inside it and a
      // halted hart reads and executes there. A NULL-pointer dereference therefore stays
      // SILENT. Do not claim this map fixes null-deref. See P15-OPTION-A-DATA-MAP.md 3.
      //
      // The generator additionally emits VtDataRegionAL / VtDataRegionAA / VtDataRegionRsrv
      // (atomicity + reservability PMAs). They are NOT read here yet -- cva6_cfg_t has no
      // field for them until the Layer 1 work adds the op-class-qualified fault terms to
      // pmp_data_if. Emitting them now costs nothing and keeps one source of truth.
      NrDataRegionRules: vt_pma_regions_pkg::VtNrDataRegionRules,
      DataRegionAddrBase: vt_pma_regions_pkg::VtDataRegionAddrBase,
      DataRegionLength: vt_pma_regions_pkg::VtDataRegionLength,
      DataRegionW: vt_pma_regions_pkg::VtDataRegionW,
      DataRegionAL: vt_pma_regions_pkg::VtDataRegionAL,
      DataRegionAA: vt_pma_regions_pkg::VtDataRegionAA,
      DataRegionRsrv: vt_pma_regions_pkg::VtDataRegionRsrv,
      DataRegionDbg: vt_pma_regions_pkg::VtDataRegionDbg,
      MaxOutstandingStores: unsigned'(7),
      DebugEn: bit'(1),
      AxiBurstWriteEn: bit'(0),
      IcacheByteSize: unsigned'(CVA6ConfigIcacheByteSize),
      IcacheSetAssoc: unsigned'(CVA6ConfigIcacheSetAssoc),
      IcacheLineWidth: unsigned'(CVA6ConfigIcacheLineWidth),
      DCacheType: CVA6ConfigDcacheType,
      DcacheByteSize: unsigned'(CVA6ConfigDcacheByteSize),
      DcacheSetAssoc: unsigned'(CVA6ConfigDcacheSetAssoc),
      DcacheLineWidth: unsigned'(CVA6ConfigDcacheLineWidth),
      DcacheFlushOnFence: unsigned'(CVA6ConfigDcacheFlushOnFence),
      DcacheInvalidateOnFlush: unsigned'(CVA6ConfigDcacheInvalidateOnFlush),
      DataUserEn: unsigned'(CVA6ConfigDataUserEn),
      WtDcacheWbufDepth: int'(CVA6ConfigWtDcacheWbufDepth),
      FetchUserWidth: unsigned'(CVA6ConfigFetchUserWidth),
      FetchUserEn: unsigned'(CVA6ConfigFetchUserEn),
      InstrTlbEntries: int'(16),
      DataTlbEntries: int'(16),
      UseSharedTlb: bit'(0),
      SharedTlbDepth: int'(64),
      NrLoadPipeRegs: int'(CVA6ConfigNrLoadPipeRegs),
      NrStorePipeRegs: int'(CVA6ConfigNrStorePipeRegs),
      DcacheIdWidth: int'(CVA6ConfigDcacheIdWidth)
  };

endpackage
