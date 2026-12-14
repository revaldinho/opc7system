        # opc7sys_strings.s - the boot ROM's strings (14/12/2026; until then in opc7sys_loader.s and
        # opc7sys_boot.s, which print them): among the tables, after the font and the keyboard's (assembled
        # at TBL into the table ROM, copied to RAM at reset: their RAM addresses are label - TBL). Packed
        # four characters a word (BSTRING: the first in the low byte), each ending with a zero word; puts
        # (opc7sys_loader.s) skips zero bytes, the padding where a string's lines join.

        # the loader's
s_banner:
        BSTRING "\r\nOPC7HP boot loader\r\n"
        WORD    0
s_prompt:
        BSTRING "> "
        WORD    0
s_error:
        BSTRING "?\r\n"
        WORD    0
s_crlf:
        BSTRING "\r\n"
        WORD    0
s_help:
        BSTRING ":AAAAANNW..WCCCCCCCC  store NN words at AAAAA (sum with C..C = 0)\r\n"
        BSTRING "g [addr]   run (from 02000)\r\nr addr [n] read\r\n"
        BSTRING "z addr n   zero\r\nc addr n   sum\r\n"
        WORD    0

        # the boot's (opc7sys_boot.s): why the CLI wasn't started, for the loader to print
s_nocard:
        BSTRING "boot: no SD card\r\n"
        WORD    0
s_nofs: BSTRING "boot: no FAT filesystem\r\n"
        WORD    0
s_nocli:
        BSTRING "boot: no CLI.BIN\r\n"
        WORD    0
s_bad:  BSTRING "boot: CLI.BIN is not a program\r\n"
        WORD    0
s_boot: BSTRING "boot: CLI.BIN\r\n"
        WORD    0
s_short:
        BSTRING "boot: CLI.BIN is too short\r\n"
        WORD    0
s_sum:  BSTRING "boot: CLI.BIN's checksum is wrong\r\n"
        WORD    0
