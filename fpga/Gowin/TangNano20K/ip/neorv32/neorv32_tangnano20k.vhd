-- ================================================================================
-- neorv32_tangnano20k -- NEORV32 processor configuration for the Tang Nano 20K.
--
-- Thin wrapper around neorv32_top (third_party/neorv32) that fixes the
-- configuration and exposes only plain std_ulogic(_vector) ports, so the
-- SystemVerilog board top can instantiate it after GHDL synthesis.
--
--   CPU     rv32imc + Zicsr + Zicntr, DSP multiplier, barrel shifter
--   boot    BOOT_MODE_SELECT = 2: run straight from IMEM, which is a ROM
--           pre-initialized with the application image (neorv32_imem_image,
--           generated from software/neorv32 by `make sw`)
--   IMEM    0x0000_0000, IMEM_SIZE bytes (ROM)
--   DMEM    0x8000_0000, DMEM_SIZE bytes
--   XBUS    every other address outside the IO region (0xFFE0_0000..) goes
--           out on the XBUS ports, decoded in board_dependent_top
--   IO      UART0, GPIO (8 in / 8 out), CLINT (machine timer)
-- ================================================================================

library ieee;
use ieee.std_logic_1164.all;

library neorv32;
use neorv32.neorv32_package.all;

entity neorv32_tangnano20k is
  generic (
    CLOCK_FREQUENCY : natural := 27000000; -- clk_i in Hz
    IMEM_SIZE       : natural := 32*1024;  -- bytes, power of two
    DMEM_SIZE       : natural := 16*1024   -- bytes, power of two
  );
  port (
    clk_i        : in  std_ulogic;
    rstn_i       : in  std_ulogic;                     -- async, low-active
    -- UART0 --
    uart0_txd_o  : out std_ulogic;
    uart0_rxd_i  : in  std_ulogic;
    -- GPIO --
    gpio_o       : out std_ulogic_vector(7 downto 0);
    gpio_i       : in  std_ulogic_vector(7 downto 0);
    -- XBUS (Wishbone-style, see neorv32_xbus.vhd) --
    xbus_adr_o   : out std_ulogic_vector(31 downto 0);
    xbus_dat_o   : out std_ulogic_vector(31 downto 0);
    xbus_sel_o   : out std_ulogic_vector(3 downto 0);
    xbus_we_o    : out std_ulogic;
    xbus_stb_o   : out std_ulogic;
    xbus_cyc_o   : out std_ulogic;
    xbus_dat_i   : in  std_ulogic_vector(31 downto 0);
    xbus_ack_i   : in  std_ulogic;
    xbus_err_i   : in  std_ulogic
  );
end entity;

architecture neorv32_tangnano20k_rtl of neorv32_tangnano20k is

  signal gpio_out : std_ulogic_vector(31 downto 0);
  signal gpio_in  : std_ulogic_vector(31 downto 0);

begin

  neorv32_top_inst: neorv32_top
  generic map (
    CLOCK_FREQUENCY   => CLOCK_FREQUENCY,
    BOOT_MODE_SELECT  => 2,            -- boot from pre-initialized IMEM
    -- CPU --
    RISCV_ISA_C       => true,
    RISCV_ISA_M       => true,
    RISCV_ISA_Zicntr  => true,         -- cycle/instret counters (timing in the shell)
    CPU_FAST_MUL_EN   => true,         -- multiplier in DSP blocks
    CPU_FAST_SHIFT_EN => true,
    -- memories --
    IMEM_EN           => true,
    IMEM_SIZE         => IMEM_SIZE,
    DMEM_EN           => true,
    DMEM_SIZE         => DMEM_SIZE,
    -- external bus --
    XBUS_EN           => true,
    XBUS_TIMEOUT      => 1024,         -- unanswered XBUS access -> bus error
    -- IO --
    IO_GPIO_NUM       => 8,
    IO_CLINT_EN       => true,
    IO_UART0_EN       => true,
    IO_UART0_RX_FIFO  => 64,           -- room for a pasted line at 115200 baud
    IO_UART0_TX_FIFO  => 16
  )
  port map (
    clk_i       => clk_i,
    rstn_i      => rstn_i,
    -- XBUS --
    xbus_adr_o  => xbus_adr_o,
    xbus_dat_o  => xbus_dat_o,
    xbus_cti_o  => open,
    xbus_tag_o  => open,
    xbus_we_o   => xbus_we_o,
    xbus_sel_o  => xbus_sel_o,
    xbus_stb_o  => xbus_stb_o,
    xbus_cyc_o  => xbus_cyc_o,
    xbus_dat_i  => xbus_dat_i,
    xbus_ack_i  => xbus_ack_i,
    xbus_err_i  => xbus_err_i,
    -- GPIO --
    gpio_o      => gpio_out,
    gpio_i      => gpio_in,
    -- UART0 --
    uart0_txd_o => uart0_txd_o,
    uart0_rxd_i => uart0_rxd_i
  );

  gpio_o  <= gpio_out(7 downto 0);
  gpio_in <= x"000000" & gpio_i;

end architecture;
