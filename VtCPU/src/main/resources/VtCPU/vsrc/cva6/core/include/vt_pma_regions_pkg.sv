// GENERATED FILE -- DO NOT EDIT BY HAND.
//
// Emitted by VtCPU.VtPmaTableGen from the TileLink diplomacy graph.
//   config : LazyScope named VtCPU_tile
//   tile   : 0
//
// Source of truth: the managers visible to this tile (BaseTile.unifyManagers),
// the same view rocket/PMA.scala's PMAChecker reads via manager.findSafe.
// Attribute mapping is one-for-one with PMA.scala:41-48 -- see VtPmaTableGen.scala.
//
// The four columns below are what CVA6's data-side PMA check consumes. The
// trailing R/PP/X/regionType fields in the overview are NOT consumed; they are
// printed so a reviewer can check the four against everything the graph knows.
//
// Region overview (rule 0 = lowest address):
//   rule 10  0x00080000000 .. 0x00090000000  size 0x10000000     W=1  AL=1  AA=1  RSRV=1  | R=1 PP=1 X=1 DBG=0 DENY=1 CACHED      system        cache-controller
//   rule  9  0x00010020000 .. 0x00010021000  size 0x1000         W=1  AL=1  AA=1  RSRV=0  | R=1 PP=1 X=0 DBG=0 DENY=0 GET_EFFECTS uart_0        serial
//   rule  8  0x0000c000000 .. 0x00010000000  size 0x4000000      W=1  AL=1  AA=1  RSRV=0  | R=1 PP=1 X=0 DBG=0 DENY=0 GET_EFFECTS plic          interrupt-controller
//   rule  7  0x00008000000 .. 0x00008010000  size 0x10000        W=1  AL=1  AA=1  RSRV=1  | R=1 PP=1 X=1 DBG=0 DENY=0 CACHED      ram           cache-controller
//   rule  6  0x00002010000 .. 0x00002011000  size 0x1000         W=1  AL=1  AA=1  RSRV=0  | R=1 PP=1 X=0 DBG=0 DENY=0 GET_EFFECTS ctrls         cache-controller
//   rule  5  0x00002000000 .. 0x00002010000  size 0x10000        W=1  AL=1  AA=1  RSRV=0  | R=1 PP=1 X=0 DBG=0 DENY=0 GET_EFFECTS clint         clint
//   rule  4  0x00000110000 .. 0x00000111000  size 0x1000         W=1  AL=1  AA=1  RSRV=0  | R=1 PP=1 X=0 DBG=0 DENY=0 GET_EFFECTS reset_setter  tile-reset-setter
//   rule  3  0x00000100000 .. 0x00000101000  size 0x1000         W=1  AL=1  AA=1  RSRV=0  | R=1 PP=1 X=0 DBG=0 DENY=0 GET_EFFECTS clock_gater   clock-gater
//   rule  2  0x00000010000 .. 0x00000020000  size 0x10000        W=0  AL=0  AA=0  RSRV=0  | R=1 PP=0 X=1 DBG=0 DENY=0 UNCACHED    bootrom       rom
//   rule  1  0x00000001000 .. 0x00000002000  size 0x1000         W=1  AL=1  AA=1  RSRV=0  | R=1 PP=1 X=0 DBG=0 DENY=0 GET_EFFECTS pbus          boot-address-reg
//   rule  0  0x00000000000 .. 0x00000001000  size 0x1000         W=1  AL=1  AA=1  RSRV=0  | R=1 PP=1 X=1 DBG=1 DENY=0 GET_EFFECTS dmInner       debug-controller
//
// EXCLUDED from the legal map -- these ARE managers in the graph (findSafe would
// return true for them) but are deliberately left illegal. Accesses here fault.
//   0x00000003000 .. 0x00000004000  error          VOLATILE    -- TLError sink: exists to answer `denied`, which CVA6 drops (base P-15 finding)
//
// No problems reported: every visible manager is representable as base+length.
//
package vt_pma_regions_pkg;

  // 1'b1 iff every visible manager was representable. The step that wires this
  // table into config_pkg must refuse to build when this is 1'b0.
  localparam logic VtPmaTableComplete = 1'b1;

  localparam int unsigned VtNrDataRegionRules = 11;

  localparam logic [15:0][63:0] VtDataRegionAddrBase = {
      64'h0000_0000_0000_0000,  // rule 15  (unused)
      64'h0000_0000_0000_0000,  // rule 14  (unused)
      64'h0000_0000_0000_0000,  // rule 13  (unused)
      64'h0000_0000_0000_0000,  // rule 12  (unused)
      64'h0000_0000_0000_0000,  // rule 11  (unused)
      64'h0000_0000_8000_0000,  // rule 10  system
      64'h0000_0000_1002_0000,  // rule  9  uart_0
      64'h0000_0000_0c00_0000,  // rule  8  plic
      64'h0000_0000_0800_0000,  // rule  7  ram
      64'h0000_0000_0201_0000,  // rule  6  ctrls
      64'h0000_0000_0200_0000,  // rule  5  clint
      64'h0000_0000_0011_0000,  // rule  4  reset_setter
      64'h0000_0000_0010_0000,  // rule  3  clock_gater
      64'h0000_0000_0001_0000,  // rule  2  bootrom
      64'h0000_0000_0000_1000,  // rule  1  pbus
      64'h0000_0000_0000_0000   // rule  0  dmInner
  };

  localparam logic [15:0][63:0] VtDataRegionLength = {
      64'h0000_0000_0000_0000,  // rule 15  (unused)
      64'h0000_0000_0000_0000,  // rule 14  (unused)
      64'h0000_0000_0000_0000,  // rule 13  (unused)
      64'h0000_0000_0000_0000,  // rule 12  (unused)
      64'h0000_0000_0000_0000,  // rule 11  (unused)
      64'h0000_0000_1000_0000,  // rule 10  system
      64'h0000_0000_0000_1000,  // rule  9  uart_0
      64'h0000_0000_0400_0000,  // rule  8  plic
      64'h0000_0000_0001_0000,  // rule  7  ram
      64'h0000_0000_0000_1000,  // rule  6  ctrls
      64'h0000_0000_0001_0000,  // rule  5  clint
      64'h0000_0000_0000_1000,  // rule  4  reset_setter
      64'h0000_0000_0000_1000,  // rule  3  clock_gater
      64'h0000_0000_0001_0000,  // rule  2  bootrom
      64'h0000_0000_0000_1000,  // rule  1  pbus
      64'h0000_0000_0000_1000   // rule  0  dmInner
  };

  // Write permission: supportsPutFull. A store/AMO to a region with W=0 must fault.
  localparam logic [15:0] VtDataRegionW = {
      1'b0,  // rule 15  (unused)
      1'b0,  // rule 14  (unused)
      1'b0,  // rule 13  (unused)
      1'b0,  // rule 12  (unused)
      1'b0,  // rule 11  (unused)
      1'b1,  // rule 10  system
      1'b1,  // rule  9  uart_0
      1'b1,  // rule  8  plic
      1'b1,  // rule  7  ram
      1'b1,  // rule  6  ctrls
      1'b1,  // rule  5  clint
      1'b1,  // rule  4  reset_setter
      1'b1,  // rule  3  clock_gater
      1'b0,  // rule  2  bootrom
      1'b1,  // rule  1  pbus
      1'b1   // rule  0  dmInner
  };

  // AMO PMA, logical class (priv-spec 3.6.3.1 AMOLogical): supportsLogical.
  localparam logic [15:0] VtDataRegionAL = {
      1'b0,  // rule 15  (unused)
      1'b0,  // rule 14  (unused)
      1'b0,  // rule 13  (unused)
      1'b0,  // rule 12  (unused)
      1'b0,  // rule 11  (unused)
      1'b1,  // rule 10  system
      1'b1,  // rule  9  uart_0
      1'b1,  // rule  8  plic
      1'b1,  // rule  7  ram
      1'b1,  // rule  6  ctrls
      1'b1,  // rule  5  clint
      1'b1,  // rule  4  reset_setter
      1'b1,  // rule  3  clock_gater
      1'b0,  // rule  2  bootrom
      1'b1,  // rule  1  pbus
      1'b1   // rule  0  dmInner
  };

  // AMO PMA, arithmetic class (priv-spec 3.6.3.1 AMOArithmetic): supportsArithmetic.
  localparam logic [15:0] VtDataRegionAA = {
      1'b0,  // rule 15  (unused)
      1'b0,  // rule 14  (unused)
      1'b0,  // rule 13  (unused)
      1'b0,  // rule 12  (unused)
      1'b0,  // rule 11  (unused)
      1'b1,  // rule 10  system
      1'b1,  // rule  9  uart_0
      1'b1,  // rule  8  plic
      1'b1,  // rule  7  ram
      1'b1,  // rule  6  ctrls
      1'b1,  // rule  5  clint
      1'b1,  // rule  4  reset_setter
      1'b1,  // rule  3  clock_gater
      1'b0,  // rule  2  bootrom
      1'b1,  // rule  1  pbus
      1'b1   // rule  0  dmInner
  };

  // Reservability PMA (priv-spec 3.6.3.2): supportsAcquireB, mirroring Rocket's
  // lrscAllowed = c_array (TLB.scala:580) -- LR/SC are allowed only where the
  // reservation can live in a coherent cache.
  localparam logic [15:0] VtDataRegionRsrv = {
      1'b0,  // rule 15  (unused)
      1'b0,  // rule 14  (unused)
      1'b0,  // rule 13  (unused)
      1'b0,  // rule 12  (unused)
      1'b0,  // rule 11  (unused)
      1'b1,  // rule 10  system
      1'b0,  // rule  9  uart_0
      1'b0,  // rule  8  plic
      1'b1,  // rule  7  ram
      1'b0,  // rule  6  ctrls
      1'b0,  // rule  5  clint
      1'b0,  // rule  4  reset_setter
      1'b0,  // rule  3  clock_gater
      1'b0,  // rule  2  bootrom
      1'b0,  // rule  1  pbus
      1'b0   // rule  0  dmInner
  };

  // DEBUG-ONLY regions: a rule with this bit set matches only while the hart is in debug
  // mode. The debug module is the only one -- its whole register map is touched solely by
  // the debug ROM a HALTED hart runs, so a data access here from normal execution is never
  // legitimate. Without this the region must be mapped legal (HaltAddress/ExceptionAddress
  // live in it) and a NULL-pointer dereference completes silently.
  localparam logic [15:0] VtDataRegionDbg = {
      1'b0,  // rule 15  (unused)
      1'b0,  // rule 14  (unused)
      1'b0,  // rule 13  (unused)
      1'b0,  // rule 12  (unused)
      1'b0,  // rule 11  (unused)
      1'b0,  // rule 10  system
      1'b0,  // rule  9  uart_0
      1'b0,  // rule  8  plic
      1'b0,  // rule  7  ram
      1'b0,  // rule  6  ctrls
      1'b0,  // rule  5  clint
      1'b0,  // rule  4  reset_setter
      1'b0,  // rule  3  clock_gater
      1'b0,  // rule  2  bootrom
      1'b0,  // rule  1  pbus
      1'b1   // rule  0  dmInner
  };

endpackage
