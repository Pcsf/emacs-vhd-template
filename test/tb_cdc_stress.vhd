-- fifo_async and bus_sync_handshake at ten clock ratios, from equal clocks to
-- 1:116 in both directions, with random stalls on both sides.  Each case
-- checks that every word arrives once, in order, that the FIFO really ran
-- full or empty, that a reset with words in the FIFO or a word in flight in
-- the handshake drops them cleanly, with the two resets in either order, and
-- that every crossing takes two flops.  The planted
-- faults in test/cdc_mutants.txt must each make this testbench fail.  Run by
-- `make check'.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

entity tb_cdc_stress_case is
  generic (
    G_T_A_PS : positive := 10000;   -- write / source clock period in ps
    G_T_B_PS : positive := 13000;   -- read / destination clock period in ps
    G_WR_PCT : natural  := 70;      -- chance of a write offer per wr_clk
    G_RD_PCT : natural  := 70       -- chance of a read request per rd_clk
  );
  port (
    done : out boolean
  );
end entity tb_cdc_stress_case;

architecture sim of tb_cdc_stress_case is

  constant T_A : time := G_T_A_PS * 1 ps;
  constant T_B : time := G_T_B_PS * 1 ps;

  constant C_FIFO_WORDS : natural := 4000;
  constant C_HS_WORDS   : natural := 500;
  -- Far beyond the slowest case; only a stalled design reaches it.
  constant T_LIMIT : time := 60000 * (T_A + T_B);

  signal clk_a, clk_b : std_logic := '0';
  signal rst_a, rst_b : std_logic := '1';
  signal done_i       : boolean := false;

  signal wr_en, full, rd_en, rd_valid, empty : std_logic := '0';
  signal wr_data, rd_data : std_logic_vector(7 downto 0) := (others => '0');
  signal saw_full, saw_empty : boolean := false;
  signal fifo_done : boolean := false;
  signal fifo_stream_done : boolean := false;
  signal fifo_seg    : natural := 0;   -- stretch of words between two resets
  signal fifo_seg_rd : natural := 0;   -- words of it read so far

  constant C_DEPTH : positive := 16;
  type t_times is array (0 to 63) of time;
  signal wr_time, rd_time : t_times := (others => 0 ns);   -- of each access
  signal wr_cnt, rd_cnt   : natural := 0;   -- writes accepted, reads started

  signal src_data, dst_data : std_logic_vector(15 downto 0) := (others => '0');
  signal src_send, src_ready, dst_valid : std_logic := '0';
  signal hs_rst_a, hs_rst_b : std_logic := '1';
  signal hs_last  : std_logic_vector(15 downto 0) := (others => '0');
  signal hs_count : natural := 0;   -- words delivered
  signal hs_done  : boolean := false;
  signal hs_t_acc, hs_t_valid : time := 0 ns;   -- last accept, last delivery
  signal hs_flying : boolean := false;          -- accepted, not yet delivered

  constant C_POISON : std_logic_vector(15 downto 0) := x"DEAD";
  constant C_FIFO_POISON : std_logic_vector(7 downto 0) := x"EE";

  function fifo_word (n : natural) return std_logic_vector is
  begin
    return std_logic_vector(to_unsigned(n mod 256, 8));
  end function fifo_word;

  function seg_word (seg, n : natural) return std_logic_vector is
  begin
    return std_logic_vector(to_unsigned((seg * 37 + n * 3 + 1) mod 256, 8));
  end function seg_word;

  function hs_word (n : natural) return std_logic_vector is
  begin
    return std_logic_vector(to_unsigned((n * 257 + 1) mod 65536, 16));
  end function hs_word;

begin

  done <= done_i;

  clk_a <= not clk_a after T_A / 2 when not done_i else '0';
  clk_b <= not clk_b after T_B / 2 when not done_i else '0';

  -- fifo_async ---------------------------------------------------------------
  u_fifo : entity work.fifo_async
    generic map (G_WIDTH => 8, G_DEPTH_LOG2 => 4)
    port map (wr_clk => clk_a, wr_rst => rst_a, wr_en => wr_en,
              wr_data => wr_data, full => full,
              rd_clk => clk_b, rd_rst => rst_b, rd_en => rd_en,
              rd_data => rd_data, rd_valid => rd_valid, empty => empty);

  p_wr : process
    variable s1 : positive := 11;
    variable s2 : positive := 97;
    variable r  : real;
    variable n  : natural := 0;   -- words accepted
    variable m  : natural;

    procedure put (word : std_logic_vector(7 downto 0)) is
    begin
      wr_en   <= '1';
      wr_data <= word;
      loop
        wait until rising_edge(clk_a);
        exit when full = '0';
      end loop;
      wr_en <= '0';
    end procedure put;

    procedure wait_rd (edges : natural) is
    begin
      for i in 1 to edges loop
        wait until rising_edge(clk_b);
      end loop;
    end procedure wait_rd;
  begin
    wait for 8 * T_A + 8 * T_B;
    wait until rising_edge(clk_a);
    rst_a <= '0';
    wait until rising_edge(clk_b);
    rst_b <= '0';
    while n < C_FIFO_WORDS loop
      wait until rising_edge(clk_a);
      if wr_en = '1' and full = '0' then
        n := n + 1;
      end if;
      if full = '1' and n > 0 then
        saw_full <= true;
      end if;
      uniform(s1, s2, r);
      if n < C_FIFO_WORDS and r * 100.0 < real(G_WR_PCT) then
        wr_en   <= '1';
        wr_data <= fifo_word(n);
      else
        wr_en <= '0';
      end if;
    end loop;
    wr_en <= '0';
    wait until fifo_stream_done;

    -- Six resets with words in the FIFO, asserted and released in both
    -- orders.  A word offered in reset must be refused, nothing may come out
    -- afterwards, and the words written next must arrive whole.
    for k in 0 to 5 loop
      m := 5 + 2 * k;
      for i in 0 to m - 1 loop
        put(seg_word(fifo_seg, i));
      end loop;
      if fifo_seg_rd /= m then
        wait until fifo_seg_rd = m;
      end if;
      for i in m to m + 11 loop
        put(seg_word(fifo_seg, i));
      end loop;
      if k mod 2 = 0 then
        rst_a   <= '1';
        wr_en   <= '1';
        wr_data <= C_FIFO_POISON;
        wait until rising_edge(clk_b);
        rst_b <= '1';
      else
        wait until rising_edge(clk_b);
        rst_b <= '1';
        wait until rising_edge(clk_a);
        rst_a   <= '1';
        wr_en   <= '1';
        wr_data <= C_FIFO_POISON;
      end if;
      wait until rising_edge(clk_a);
      for i in 1 to 6 loop
        wait until rising_edge(clk_a);
        assert full = '1'
          report "fifo_async: not full during reset" severity failure;
      end loop;
      wait_rd(4);
      fifo_seg <= fifo_seg + 1;
      wait_rd(2);
      if k mod 4 < 2 then
        wait until rising_edge(clk_a);
        rst_a <= '0';
        wr_en <= '0';
        wait until rising_edge(clk_b);
        rst_b <= '0';
      else
        rst_b <= '0';
        wait until rising_edge(clk_a);
        rst_a <= '0';
        wr_en <= '0';
      end if;
      wait_rd(6);
      for i in 1 to 6 loop
        wait until rising_edge(clk_a);
      end loop;
      assert fifo_seg_rd = 0
        report "fifo_async: a word appeared after reset" severity failure;
      assert empty = '1' and full = '0'
        report "fifo_async: not empty after reset" severity failure;
    end loop;

    m := 9;
    for i in 0 to m - 1 loop
      put(seg_word(fifo_seg, i));
    end loop;
    if fifo_seg_rd /= m then
      wait until fifo_seg_rd = m;
    end if;
    wait_rd(20);
    assert fifo_seg_rd = m and empty = '1'
      report "fifo_async: wrong number of words after the last reset"
      severity failure;
    fifo_done <= true;
    wait;
  end process p_wr;

  p_rd : process
    variable s1 : positive := 5;
    variable s2 : positive := 1234;
    variable r  : real;
    variable n  : natural := 0;   -- words received
    variable in_rst : boolean := false;
  begin
    wait until rst_a = '0' and rst_b = '0';
    while n < C_FIFO_WORDS loop
      wait until rising_edge(clk_b);
      if rd_valid = '1' then
        assert rd_data = fifo_word(n)
          report "fifo_async: word " & integer'image(n) & " is wrong"
          severity failure;
        n := n + 1;
      end if;
      if empty = '1' and n > 0 and n < C_FIFO_WORDS then
        saw_empty <= true;
      end if;
      uniform(s1, s2, r);
      if r * 100.0 < real(G_RD_PCT) then
        rd_en <= '1';
      else
        rd_en <= '0';
      end if;
    end loop;
    rd_en <= '0';
    for i in 1 to 20 loop
      wait until rising_edge(clk_b);
      assert rd_valid = '0'
        report "fifo_async: a word after the last one" severity failure;
    end loop;
    assert empty = '1'
      report "fifo_async: not empty at the end" severity failure;
    assert saw_full or saw_empty
      report "fifo_async: never full and never empty, the case tests nothing"
      severity failure;
    fifo_stream_done <= true;

    -- The resets: every word read must be the next one of its stretch.
    n := 0;
    loop
      wait until rising_edge(clk_b);
      if rd_valid = '1' then
        assert not in_rst
          report "fifo_async: a word during reset" severity failure;
        assert rd_data = seg_word(fifo_seg, n)
          report "fifo_async: wrong word after a reset" severity failure;
        n := n + 1;
      end if;
      in_rst := rst_b = '1';
      if in_rst then
        n := 0;
      end if;
      fifo_seg_rd <= n;
      uniform(s1, s2, r);
      if r * 100.0 < real(G_RD_PCT) then
        rd_en <= '1';
      else
        rd_en <= '0';
      end if;
    end loop;
  end process p_rd;

  p_fifo_wr_time : process (clk_a)
  begin
    if rising_edge(clk_a) then
      if rst_a = '1' then
        wr_cnt <= 0;
      elsif wr_en = '1' and full = '0' then
        wr_time(wr_cnt mod 64) <= now;
        wr_cnt <= wr_cnt + 1;
      end if;
    end if;
  end process p_fifo_wr_time;

  p_fifo_rd_time : process (clk_b)
  begin
    if rising_edge(clk_b) then
      if rst_b = '1' then
        rd_cnt <= 0;
      elsif rd_en = '1' and empty = '0' then
        rd_time(rd_cnt mod 64) <= now;
        rd_cnt <= rd_cnt + 1;
      end if;
    end if;
  end process p_fifo_rd_time;

  -- A flag may follow the other side's pointer only after that pointer has
  -- passed two flops on this side, which takes more than two periods.  A
  -- synchronizer of one flop gives the same data and is caught only here.
  p_fifo_stages : process (empty, full)
  begin
    if empty'event and empty = '0' and rst_a = '0' and rst_b = '0' then
      assert wr_cnt > rd_cnt
        report "fifo_async: not empty with nothing to read" severity failure;
      assert now - wr_time(rd_cnt mod 64) > 2 * T_B
        report "fifo_async: empty cleared before the write pointer " &
               "passed two flops"
        severity failure;
    end if;
    if full'event and full = '0' and wr_cnt >= C_DEPTH and rst_a = '0' then
      assert now - rd_time((wr_cnt - C_DEPTH) mod 64) > 2 * T_A
        report "fifo_async: full cleared before the read pointer " &
               "passed two flops"
        severity failure;
    end if;
  end process p_fifo_stages;

  -- bus_sync_handshake -------------------------------------------------------
  u_hs : entity work.bus_sync_handshake
    port map (src_clk => clk_a, src_rst => hs_rst_a, src_data => src_data,
              src_send => src_send, src_ready => src_ready,
              dst_clk => clk_b, dst_rst => hs_rst_b, dst_data => dst_data,
              dst_valid => dst_valid);

  -- dst_data may change only together with dst_valid, in and out of reset.
  p_dst : process (clk_b)
  begin
    if rising_edge(clk_b) then
      if dst_valid = '1' then
        assert dst_data /= C_POISON
          report "bus_sync_handshake: a word offered during reset arrived"
          severity failure;
        assert hs_count >= C_HS_WORDS or dst_data = hs_word(hs_count)
          report "bus_sync_handshake: word " & integer'image(hs_count) &
                 " is wrong" severity failure;
        hs_last  <= dst_data;
        hs_count <= hs_count + 1;
      else
        assert dst_data = hs_last
          report "bus_sync_handshake: dst_data changed without dst_valid"
          severity failure;
      end if;
    end if;
  end process p_dst;

  p_hs_time : process (clk_a, dst_valid, hs_rst_a)
  begin
    if hs_rst_a = '1' or (dst_valid'event and dst_valid = '1') then
      hs_flying <= false;
    elsif rising_edge(clk_a) and src_send = '1' and src_ready = '1' then
      assert not hs_flying
        report "bus_sync_handshake: word accepted with another in flight"
        severity failure;
      hs_flying <= true;
      hs_t_acc  <= now;
    end if;
  end process p_hs_time;

  -- Same rule as for the FIFO flags, for the request and the acknowledge.
  p_hs_stages : process (dst_valid, src_ready)
  begin
    if dst_valid'event and dst_valid = '1' then
      assert now - hs_t_acc > 2 * T_B
        report "bus_sync_handshake: word delivered before the request " &
               "passed two flops"
        severity failure;
      hs_t_valid <= now;
    end if;
    if src_ready'event and src_ready = '1' and hs_rst_a = '0' then
      assert now - hs_t_valid > T_A          -- src_ready is not registered
        report "bus_sync_handshake: ready before the acknowledge " &
               "passed two flops"
        severity failure;
    end if;
  end process p_hs_stages;

  -- First a stream: src_data changes on every clock, also while a transfer
  -- is in flight, so only the frozen copy gives the right word.  Then resets
  -- that land 0 to 5 dst_clk after a word was accepted, so one of them hits
  -- the transfer in flight at every clock ratio.
  p_src : process
    variable s1    : positive := 3;
    variable s2    : positive := 77;
    variable r     : real;
    variable n     : natural := 0;   -- words accepted
    variable noise : natural := 0;
    variable count : natural;

    procedure send (word : std_logic_vector(15 downto 0)) is
    begin
      src_send <= '1';
      src_data <= word;
      loop
        wait until rising_edge(clk_a);
        exit when src_ready = '1';
      end loop;
      src_send <= '0';
    end procedure send;

    procedure wait_dst (edges : natural) is
    begin
      for i in 1 to edges loop
        wait until rising_edge(clk_b);
      end loop;
    end procedure wait_dst;
  begin
    wait for 8 * T_A + 8 * T_B;
    wait until rising_edge(clk_a);
    hs_rst_a <= '0';
    wait until rising_edge(clk_b);
    hs_rst_b <= '0';

    while n < C_HS_WORDS loop
      wait until rising_edge(clk_a);
      if src_send = '1' and src_ready = '1' then
        n := n + 1;
      end if;
      uniform(s1, s2, r);
      if n < C_HS_WORDS and r < 0.5 then
        src_send <= '1';
        src_data <= hs_word(n);
      else
        noise    := (noise + 4093) mod 65536;
        src_send <= '0';
        src_data <= std_logic_vector(to_unsigned(noise, 16));
      end if;
    end loop;
    src_send <= '0';
    wait until hs_count = C_HS_WORDS;

    for k in 0 to 5 loop
      wait until rising_edge(clk_a);
      send(std_logic_vector(to_unsigned(16#A500# + k, 16)));
      wait_dst(k);
      if k mod 2 = 0 then
        hs_rst_b <= '1';
      end if;
      wait until rising_edge(clk_a);
      hs_rst_a <= '1';
      src_send <= '1';              -- offered during reset: must be ignored
      src_data <= C_POISON;
      if k mod 2 = 1 then
        wait until rising_edge(clk_b);
        hs_rst_b <= '1';
      end if;
      wait_dst(3);
      count := hs_count;
      for i in 1 to 8 loop
        wait until rising_edge(clk_a);
        assert src_ready = '0'
          report "bus_sync_handshake: src_ready during reset" severity failure;
      end loop;
      wait_dst(8);
      if k mod 4 < 2 then
        wait until rising_edge(clk_a);
        hs_rst_a <= '0';
        src_send <= '0';
        wait until rising_edge(clk_b);
        hs_rst_b <= '0';
      else
        hs_rst_b <= '0';
        wait until rising_edge(clk_a);
        hs_rst_a <= '0';
        src_send <= '0';
      end if;
      wait_dst(6);
      for i in 1 to 6 loop
        wait until rising_edge(clk_a);
      end loop;
      assert hs_count = count
        report "bus_sync_handshake: a word appeared during or after reset"
        severity failure;
      send(std_logic_vector(to_unsigned(16#5A00# + k, 16)));
      wait until hs_count = count + 1;
      wait until rising_edge(clk_b);
      assert hs_last = std_logic_vector(to_unsigned(16#5A00# + k, 16))
        report "bus_sync_handshake: wrong word after reset" severity failure;
    end loop;

    wait_dst(20);
    assert hs_count = count + 1
      report "bus_sync_handshake: a word after the last one" severity failure;
    hs_done <= true;
    wait;
  end process p_src;

  p_end : process
  begin
    wait until fifo_done and hs_done for T_LIMIT;
    assert fifo_done
      report "fifo_async: words missing, the case timed out" severity failure;
    assert hs_done
      report "bus_sync_handshake: words missing, the case timed out"
      severity failure;
    report "cdc_stress PASS Ta=" & integer'image(G_T_A_PS) & "ps Tb=" &
           integer'image(G_T_B_PS) & "ps wr=" & integer'image(G_WR_PCT) &
           "% rd=" & integer'image(G_RD_PCT) & "% fifo_full=" &
           boolean'image(saw_full) & " fifo_empty=" & boolean'image(saw_empty);
    done_i <= true;
    wait;
  end process p_end;

end architecture sim;

library ieee;
use ieee.std_logic_1164.all;

entity tb_cdc_stress is
end entity tb_cdc_stress;

architecture sim of tb_cdc_stress is

  type t_ints is array (0 to 9) of positive;
  constant C_T_A_PS : t_ints :=
    (10000, 13000, 2000, 41000, 10000, 10000, 3000, 1007, 7000, 811000);
  constant C_T_B_PS : t_ints :=
    (13000, 10000, 41000, 2000, 10000, 10000, 1007, 3000, 811000, 7000);
  constant C_WR_PCT : t_ints := (70, 70, 90, 90, 95, 30, 100, 100, 100, 20);
  constant C_RD_PCT : t_ints := (70, 70, 90, 90, 30, 95, 100, 100, 20, 100);

  type t_done is array (t_ints'range) of boolean;
  signal done : t_done;

begin

  g_case : for i in t_ints'range generate
    u_case : entity work.tb_cdc_stress_case
      generic map (G_T_A_PS => C_T_A_PS(i), G_T_B_PS => C_T_B_PS(i),
                   G_WR_PCT => C_WR_PCT(i), G_RD_PCT => C_RD_PCT(i))
      port map (done => done(i));
  end generate g_case;

  -- A failing case stops the run with severity failure before this point.
  p_end : process
  begin
    for i in done'range loop
      if not done(i) then
        wait until done(i);
      end if;
    end loop;
    report "TEST PASSED";
    wait;
  end process p_end;

end architecture sim;
