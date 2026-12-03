*> ===============================================================
*> InspireCommand: ./artisan inspire, as routes/console.txt names
*> it. Laravel's Artisan::command('inspire', fn () =>
*> $this->comment(Inspiring::quote())): a quote, picked at random.
*> ===============================================================
IDENTIFICATION DIVISION.
PROGRAM-ID. InspireCommand.
DATA DIVISION.
WORKING-STORAGE SECTION.
01 WS-QUOTES.
    05 FILLER PIC X(128) VALUE "Act only according to that maxim whereby you can, at the same time, will that it should become a universal law.|Immanuel Kant".
    05 FILLER PIC X(128) VALUE "An unexamined life is not worth living.|Socrates".
    05 FILLER PIC X(128) VALUE "He who is contented is rich.|Laozi".
    05 FILLER PIC X(128) VALUE "It is quality rather than quantity that matters.|Lucius Annaeus Seneca".
    05 FILLER PIC X(128) VALUE "Nothing worth having comes easy.|Theodore Roosevelt".
    05 FILLER PIC X(128) VALUE "Order your soul. Reduce your wants.|Augustine".
    05 FILLER PIC X(128) VALUE "Simplicity is the ultimate sophistication.|Leonardo da Vinci".
    05 FILLER PIC X(128) VALUE "Smile, breathe, and go slowly.|Thich Nhat Hanh".
    05 FILLER PIC X(128) VALUE "Very little is needed to make a happy life.|Marcus Aurelius".
    05 FILLER PIC X(128) VALUE "Waste no more time arguing what a good man should be, be one.|Marcus Aurelius".
    05 FILLER PIC X(128) VALUE "Well begun is half done.|Aristotle".
    05 FILLER PIC X(128) VALUE "Well done is better than well said.|Benjamin Franklin".
01 WS-QUOTE-TABLE REDEFINES WS-QUOTES.
    05 WS-QUOTE                 PIC X(128) OCCURS 12 TIMES.
01 WS-MICROS                    PIC 9(18).
01 WS-SEED                      PIC 9(9).
01 WS-PICK                      PIC 9(4) COMP.
01 WS-TEXT                      PIC X(120).
01 WS-AUTHOR                    PIC X(120).
LINKAGE SECTION.
COPY "console.cpy".
PROCEDURE DIVISION USING CONSOLE-INPUT.
    CALL "Microtime" USING WS-MICROS
    COMPUTE WS-SEED = FUNCTION MOD(WS-MICROS, 999999937)
    COMPUTE WS-PICK = FUNCTION RANDOM(WS-SEED) * 12 + 1
    MOVE SPACES TO WS-TEXT WS-AUTHOR
    UNSTRING WS-QUOTE(WS-PICK) DELIMITED BY "|" INTO WS-TEXT WS-AUTHOR
    END-UNSTRING
    DISPLAY " "
    DISPLAY "  “ " FUNCTION TRIM(WS-TEXT) " ”"
    DISPLAY "  — " FUNCTION TRIM(WS-AUTHOR)
    DISPLAY " "
    MOVE 0 TO RETURN-CODE
    GOBACK.
END PROGRAM InspireCommand.
