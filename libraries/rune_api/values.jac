"""Date, time, colour and shortcut values. Invalid inputs raise ValueError."""

obj CalendarDate {
    has year: int,
        month: int,
        day: int;

    def postinit;
    def format -> str;
}

obj ClockTime {
    has hour: int,
        minute: int,
        second: int = 0;

    def postinit;
    def format -> str;
}

obj CalendarDateTime {
    has date: CalendarDate,
        time: ClockTime;

    def format -> str;
}

obj CalendarRange {
    has start: CalendarDate,
        end: CalendarDate;

    def postinit;
    def format -> str;
}

obj HexColor {
    has code: str;

    def postinit;
    def format -> str;
}

obj KeyChord {
    has chord: str;

    def postinit;
    def format -> str;
}

def:priv padded(number: int, width: int) -> str;

def:priv numbers(text: str, separator: str, count: int) -> list[int];

def parse_date(text: str) -> CalendarDate;

def parse_time(text: str) -> ClockTime;

def parse_date_time(text: str) -> CalendarDateTime;

def parse_range(text: str) -> CalendarRange;
