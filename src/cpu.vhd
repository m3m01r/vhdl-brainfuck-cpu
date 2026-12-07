-- cpu.vhd: Simple 8-bit CPU (BrainFuck interpreter)
-- Copyright (C) 2024 Brno University of Technology,
--                    Faculty of Information Technology
-- Author(s): Tasmassys Danil <xtasmad00 AT stud.fit.vutbr.cz>
--
library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_arith.all;
use ieee.std_logic_unsigned.all;

-- ----------------------------------------------------------------------------
--                        Entity declaration
-- ----------------------------------------------------------------------------
entity cpu is
 port (
   CLK   : in std_logic;  -- hodinovy signal
   RESET : in std_logic;  -- asynchronni reset procesoru
   EN    : in std_logic;  -- povoleni cinnosti procesoru
 
   -- synchronni pamet RAM
   DATA_ADDR  : out std_logic_vector(12 downto 0); -- adresa do pameti
   DATA_WDATA : out std_logic_vector(7 downto 0); -- mem[DATA_ADDR] <- DATA_WDATA pokud DATA_EN='1'
   DATA_RDATA : in std_logic_vector(7 downto 0);  -- DATA_RDATA <- ram[DATA_ADDR] pokud DATA_EN='1'
   DATA_RDWR  : out std_logic;                    -- cteni (1) / zapis (0)
   DATA_EN    : out std_logic;                    -- povoleni cinnosti
   
   -- vstupni port
   IN_DATA   : in std_logic_vector(7 downto 0);   -- IN_DATA <- stav klavesnice pokud IN_VLD='1' a IN_REQ='1'
   IN_VLD    : in std_logic;                      -- data platna
   IN_REQ    : out std_logic;                     -- pozadavek na vstup data
   
   -- vystupni port
   OUT_DATA : out  std_logic_vector(7 downto 0);  -- zapisovana data
   OUT_BUSY : in std_logic;                       -- LCD je zaneprazdnen (1), nelze zapisovat
   OUT_INV  : out std_logic;                      -- pozadavek na aktivaci inverzniho zobrazeni (1)
   OUT_WE   : out std_logic;                      -- LCD <- OUT_DATA pokud OUT_WE='1' a OUT_BUSY='0'

   -- stavove signaly
   READY    : out std_logic;                      -- hodnota 1 znamena, ze byl procesor inicializovan a zacina vykonavat program
   DONE     : out std_logic                       -- hodnota 1 znamena, ze procesor ukoncil vykonavani programu (narazil na instrukci halt)
 );
end cpu;


-- ----------------------------------------------------------------------------
--                      Architecture declaration
-- ----------------------------------------------------------------------------
architecture behavioral of cpu is

--	signal name: std_logic_vector (3 downto 0) := (others => '0'); or std_logic; 
	signal SEL2: std_logic_vector (1 downto 0) := (others => '0');
	signal TMP_OUT: std_logic_vector (7 downto 0) := (others => '0'); -- vystup TMP
	signal PTR_OUT: std_logic_vector (12 downto 0) := (others => '0'); -- vystup PTR
	signal PC_OUT: std_logic_vector (12 downto 0) := (others => '0'); -- vystup PC
	signal CNT_OUT: std_logic_vector (7 downto 0) := (others => '0'); -- vystup CNT
	signal SEL1: std_logic; --signaly na rizeni provozu prvku procesoru
	signal PC_INC: std_logic;
	signal PC_DEC: std_logic;
	signal PTR_INC: std_logic;
	signal PTR_DEC: std_logic;
	signal CNT_INC: std_logic;
	signal CNT_DEC: std_logic;
	signal LD: std_logic;
	signal RST: std_logic;
	type state_t is (IDLE,START,INIT,SREAD, -- pocatecni stav, startovani cteni, init prp prvni vyskyt @, sread pro precteni symbolu nebo do @ nebo do 0
 			GET,READ,STOP,HALT,	--get pro ziskani dat, read pro jejich zpracovani, stop pro symbol @, halt pro vstup 00000000
			GT,LS, --stavy pro operace > and <
			PLUS1,PLUS2,PLUS3,PLUS4, 	--stavy pro operace +
			MINUS1,MINUS2,MINUS3,MINUS4, --stavy pro operace -
			DOT1,DOT2,COMMA1,COMMA2,COMMA3, --stavy pro operace ,
			LBRAC1,LBRAC2,LBRAC3,LBRAC4, --stavy pro operace [
			RBRAC1,RBRAC2,RBRAC3,RBRAC4, --stavy pro operace ]
			EXCLAM1,EXCLAM2,BUCK1,BUCK2); --stavy pro operace $
	signal state: state_t := IDLE;
	signal next_state: state_t := IDLE;

begin


	PC: process (CLK,RST)
	begin
		if RST = '1' then
			PC_OUT <= "0000000000000";
		elsif rising_edge(CLK) then
			if PC_INC = '1' then
				PC_OUT <= PC_OUT + 1;
			elsif PC_DEC = '1' then
				PC_OUT <= PC_OUT - 1;
			else
		      	PC_OUT <= PC_OUT;
			end if;
		end if;		
	end process;

	PTR: process (CLK,RST)
	begin
		if RST = '1' then
			PTR_OUT <= "0000000000000";
		elsif rising_edge(CLK) then
			if PTR_INC = '1' then
		      	PTR_OUT <= PTR_OUT + 1;	
			elsif PTR_DEC = '1' then
				PTR_OUT <= PTR_OUT - 1;
			else 
				PTR_OUT <= PTR_OUT;
			end if;
		end if;	
	end process;

	CNT: process (CLK,RST)
	begin
		if RST = '1' then
			CNT_OUT <= "00000000";
		elsif rising_edge(CLK) then
			if CNT_INC = '1' then
				CNT_OUT <= CNT_OUT + 1;
			elsif CNT_DEC = '1' then
				CNT_OUT <= CNT_OUT - 1;
			else
		    	CNT_OUT <= CNT_OUT;
			end if;
		end if;	
	end process;

	TMP: process (CLK)
	begin
		if rising_edge(CLK) then
			if LD = '1' then
			    TMP_OUT <= DATA_RDATA;
			else
				TMP_OUT <= TMP_OUT;
			end if;
		end if;
	end process;

	MX1: process (SEL1,PTR_OUT,PC_OUT)
	begin
		if SEL1 = '1' then 
			DATA_ADDR <= PC_OUT;
		elsif SEL1 = '0' then
			DATA_ADDR <= PTR_OUT;
		end if;
	end process;

	MX2: process (IN_DATA,DATA_RDATA,TMP_OUT,SEL2)
	begin
		if SEL2 = "00" then
			DATA_WDATA <= IN_DATA;
		elsif SEL2 = "01" then
			DATA_WDATA <= TMP_OUT;
		elsif SEL2 = "10" then
			DATA_WDATA <= DATA_RDATA - 1;
		elsif SEL2 = "11" then 
			DATA_WDATA <= DATA_RDATA + 1;
		end if;
	end process;

	state_reg: process (CLK)
	begin
		if RESET = '1'then
			state <= IDLE;
		elsif rising_edge(CLK) then
			if EN = '1' then
			state <= next_state;
			end if;
		end if;
	end process;

	OUT_DATA <= DATA_RDATA;

	next_state_logic: process (state,EN,CNT_OUT,DATA_RDATA,IN_VLD,OUT_BUSY) -- next state a output logic
	begin
	DONE <= '0'; --vsechny signaly implicitne nastaveny na 0, aby nevznikl latch registr
	READY <= '1'; -- pouze tento signal ma byt obvykle v 1, kdyz zacneme zpracovavat programu, a vzdycky nastavovat ho neni pohodlne :-)
	OUT_INV <= '0';
	OUT_WE <= '0';
	IN_REQ <= '0';
	CNT_DEC <= '0';
	CNT_INC <= '0';
	LD <= '0';
	PTR_DEC <= '0';
	PTR_INC <= '0';
	PC_INC <= '0';
	PC_DEC <= '0';
	SEL1 <= '0';
	SEL2 <= "00";
	RST <= '0';
	DATA_RDWR <= '0';
	DATA_EN <= '0';
		next_state <= state;
		case state is
			when IDLE =>
				RST <= '1'; --resetovani vseho pro spravne choavni pri nekolika programech za sebou
				READY <= '0'; --nulovani 
				if EN = '1' then
					next_state <= START;
				end if;
			when START => --temito stavy nastavujeme ukazatel ptr na data (znak za @) a nebo zjistime ze tam neni a skoncime 
				DATA_EN <= '1'; -- 
				DATA_RDWR <= '1';
				next_state <= SREAD;
				READY <= '0';
			when SREAD => --ukazatel implicitne je na 0 -> PTR
				READY <= '0';
				case DATA_RDATA is
					when "01000000" => 
						next_state <= INIT;
					when "00000000" =>
						next_state <= HALT;
					when others =>
						PTR_INC <= '1';	
						next_state <= START;
				end case;
			when INIT => -- inicializace processoru
				PTR_INC <= '1';
				next_state <= GET;
				SEL1 <= '1';
			when HALT => --zastaveni vykonani processoru
				PC_INC <= '0';
			when STOP =>
				DONE <= '1';
			when GET => -- pozadavek na data z pameti
				DATA_EN <= '1';
				DATA_RDWR <= '1';
				next_state <= READ;
				SEL1 <= '1'; --nastaveni ukazatele na PC
			when READ =>
				SEL1 <= '1';
				case DATA_RDATA is
					when "00101011" =>	-- podle nazev stavu je pochopitelne co je co
						next_state <= PLUS1;
					when "00101101" =>
						next_state <= MINUS1;
					when "00111110" =>
						next_state <= GT;
					when "00111100" =>
						next_state <= LS;
					when "01011011" =>
						next_state <= LBRAC1;
					when "01011101" =>
						next_state <= RBRAC1;
					when "00100100" =>
						next_state <= BUCK1;
					when "00100001" =>
						next_state <= EXCLAM1;
					when "00101110" =>
						next_state <= DOT1;
					when "00101100" =>
						next_state <= COMMA1;
					when "01000000" =>
						next_state <= STOP;
					when others => -- jestli to neni s instrukcni sady, tak to preskocime
						PC_INC <= '1';
						next_state <= GET;
				end case;
			when GT =>--posuneme se dal v datech
				PTR_INC <= '1';
				PC_INC <= '1';
				next_state <= GET;
			when LS =>--posuneme se zpatky v datech
				PTR_DEC <= '1';
				PC_INC <='1';
				next_state <= GET;
				-- -- -- vykonani instrukce +
			when PLUS1 => -- nacteme hodnotu bunky
				DATA_EN <= '1';
				DATA_RDWR <= '1';
				next_state <= PLUS2;
			when PLUS2 => -- protoze pak ji mame zapisovat nemuzeme ihned to udelat, protoze pamet tak nefunguje
				next_state <= PLUS3;
			when PLUS3 => -- nastavime data na DATA_OUT + 1 a zapiseme do dat pres ukazatel PTR, protoze SEL1 je implicitne v 0
				SEL2 <= "11";
				DATA_EN <= '1';
				DATA_RDWR <= '0';
				next_state <= PLUS4;
			when PLUS4 => -- protoze nasledujici instukce je get, ktera taky neco dela s pameti mame pockat jeden takt a pak zase zacit cist pro korektni chovani
				PC_INC <= '1';
				next_state <= GET;
				-- -- -- vykonani instrukce -
			when MINUS1 => -- nacteme hodnotu bunky
				DATA_EN <= '1';
				DATA_RDWR <= '1';
				next_state <= MINUS2;
			when MINUS2 => -- protoze pak ji mame zapisovat nemuzeme ihned to udelat, protoze pamet tak nefunguje
				next_state <= MINUS3;
			when MINUS3 => -- nastavime data na DATA_OUT - 1 a zapiseme do dat pres ukazatel PTR, protoze SEL1 je implicitne v 0
				SEL2 <= "10";
				DATA_EN <= '1';
				DATA_RDWR <= '0';
				next_state <= MINUS4;
			when MINUS4 => -- protoze nasledujici instukce je get, ktera taky neco dela s pameti mame pockat jeden takt, jinak zpusobi zacykleni
				PC_INC <= '1';
				next_state <= GET;
				-- -- -- vykonani instrukce -
			when DOT1 => -- pro vypis hodnoty na LCD, mame pockat kdyz ona to udela, a budeme cekat na konec vykonani jejich procesu a pak posleme data
				if OUT_BUSY = '1' then
					next_state <= DOT1;
				elsif OUT_BUSY = '0' then
					DATA_EN <= '1';
					DATA_RDWR <= '1';
					next_state <= DOT2;
				end if;
			when DOT2 => -- rekneme ven ze muzou to cist a je toto validne
				OUT_WE <= '1';
				next_state <= GET;
				PC_INC <= '1';
				-- -- -- vykonani instrukce ,
			when COMMA1 => -- vystavime pozadavek na data 
				IN_REQ <= '1';
				next_state <= COMMA2;
			when COMMA2 => -- cekame kdyz ty data budou a budou validni, a pak to zapiseme
				SEL1 <= '0';
				SEL2 <= "00";
				IN_REQ <= '1';
					if IN_VLD = '0' then
						next_state <= COMMA2;
					elsif IN_VLD = '1' then
						DATA_EN <= '1';
						DATA_RDWR <= '0';
						next_state <= COMMA3;
					end if;
			when COMMA3 => -- stejne, ze get taky pracuje s pameti, ale pamet pro dalsi pozadavek ma uvidet 0 na en, a jestli prijit se stavu COMMA2 do get tak to bude cykleni
				PC_INC <= '1';
				next_state <= GET;
				-- -- -- vykonani instrukce [
			when LBRAC1 => -- pozadavek na data
				SEL1 <= '0';
				DATA_EN <= '1';
				DATA_RDWR <= '1';
				next_state <= LBRAC2;
			when LBRAC2 => --jestli aktualni bunka ma 0, tak nemame delat ten cyklus, mame ho preskocit
				PC_INC <= '1';
				if DATA_RDATA = "00000000" then		
					CNT_INC <= '1';
					next_state <= LBRAC3;
				else --jestli ne, tak mame delat to co je uvnitr
				   	next_state <= GET;	
				end if;
			when LBRAC3 =>--jestli budeme preskakovat ten cyklus tak mame cist pokud neuvidime jine znaky [ a ] j protoze mame vnorene cykly, tak je taky preskocime
				SEL1 <= '1';
				if CNT_OUT = "00000000" then
					next_state <= GET;
				else 
					DATA_EN <= '1';
					DATA_RDWR <= '1';
					next_state <= LBRAC4;
				end if;
			when LBRAC4 => -- pro [ zvetcime, pro ] zmencime pocitadlo -> [  ] - ze tata zavorka se skoncila 
				if DATA_RDATA = "01011011" then--[
					CNT_INC <= '1';
					PC_INC <= '1';
					next_state <= LBRAC3;
				elsif DATA_RDATA = "01011101" then--]
					CNT_DEC <= '1';
					PC_INC <= '1';
					next_state <= LBRAC3;
				else --jestli to neni zavorka tak to preskocime
					PC_INC <= '1';
					next_state <= LBRAC3;
				end if;
				-- -- -- vykonani instrukce ]
			when RBRAC1 => -- precteme hodnotu aktualni bunky, pro zjisteni zda mame ten cyklus zpracovavat
				SEL1 <= '0';
				DATA_EN <= '1';	
				DATA_RDWR <= '1';
				next_state <= RBRAC2;
			when RBRAC2 => -- jestli je 0, tak ten cyklus se skoncil, a jdeme dal
				if DATA_RDATA = "00000000" then
					PC_INC <= '1';
					next_state <= GET;
				else 	--jinak mame se vratit zpet
					CNT_INC <= '1';
					PC_DEC <= '1';
					next_state <= RBRAC3;
				end if;
			when RBRAC3 => --pokud CNT neni null znemana ze ty cykly vnorene a ne, nejsou ukoncene, a mame se vracet dal
				SEL1 <= '1';
				if CNT_OUT = "00000000" then
					next_state <= GET;
					PC_INC <= '1';
				else 
					DATA_EN <= '1';
					DATA_RDWR <= '1';
					next_state <= RBRAC4;
				end if;
			when RBRAC4 => -- skoncime jen kdyz bude stejny pocet levych a pravych zavorek
				if DATA_RDATA = "01011011" then  --[
					CNT_DEC <= '1';
					PC_DEC <= '1';
					next_state <= RBRAC3;
				elsif DATA_RDATA = "01011101" then --]
					CNT_INC <= '1';
					PC_DEC <= '1';
					next_state <= RBRAC3;
				else
					PC_DEC <= '1';
					next_state <= RBRAC3;
				end if;
				-- -- -- vykonani instrukce !
			when EXCLAM1 => --zapisovani dat z tmp do aktualni bunky -> precteme je z tmp a zapiseme do pameti
				SEL1 <= '0';
				SEL2 <= "01";
				DATA_EN <= '1';
				DATA_RDWR <= '0';
				next_state <= EXCLAM2;
			when EXCLAM2 =>	-- stejne jako v ostatnich stavech kde pracujeme s pameti - ma to pockat
				next_state <= GET;
				PC_INC <= '1';
				-- -- -- vykonani instrukce $
			when BUCK1 => -- zapisovani dat do tmp -> vypiseme je na DBUS
				DATA_EN <= '1';
				DATA_RDWR <= '1';
				next_state <= BUCK2;
			when BUCK2 =>	-- zapiseme do tmp hodnoty te bunky 
				LD <= '1';
				next_state <= GET;
				PC_INC <= '1';
			end case;
	end process;

 -- pri tvorbe kodu reflektujte rady ze cviceni INP, zejmena mejte na pameti, ze 
 --   - nelze z vice procesu ovladat stejny signal,
 --   - je vhodne mit jeden proces pro popis jedne hardwarove komponenty, protoze pak
 --      - u synchronnich komponent obsahuje sensitivity list pouze CLK a RESET a 
 --      - u kombinacnich komponent obsahuje sensitivity list vsechny ctene signaly. 

end behavioral;

