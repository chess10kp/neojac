impl padded(number: int, width: int) -> str {
    text = str(number);
    while len(text) < width {
        text = "0" + text;
    }
    return text;
}

impl numbers(text: str, separator: str, count: int) -> list[int] {
    parts = text.split(separator);
    if len(parts) != count or not all([part.isdigit() for part in parts]) {
        raise ValueError(
            f"expected {count} numbers split by '{separator}', not '{text}'"
        );
    }
    return [int(part) for part in parts];
}

impl CalendarDate.postinit {
    days = 31;
    if self.month in [4, 6, 9, 11] {
        days = 30;
    } elif self.month == 2 {
        leap = (self.year % 4 == 0 and self.year % 100 != 0) or self.year % 400 == 0;
        days = 29 if leap else 28;
    }
    if (
        self.year < 1
        or self.year > 9999
        or self.month < 1
        or self.month > 12
        or self.day < 1
        or self.day > days
    ) {
        raise ValueError(f"no such date: {self.year}-{self.month}-{self.day}");
    }
}

impl CalendarDate.format -> str {
    return padded(self.year, 4)
        + "-"
        + padded(self.month, 2)
        + "-"
        + padded(self.day, 2);
}

impl ClockTime.postinit {
    if (
        self.hour < 0
        or self.hour > 23
        or self.minute < 0
        or self.minute > 59
        or self.second < 0
        or self.second > 59
    ) {
        raise ValueError(f"no such time: {self.hour}:{self.minute}:{self.second}");
    }
}

impl ClockTime.format -> str {
    return padded(self.hour, 2)
        + ":"
        + padded(self.minute, 2)
        + ":"
        + padded(self.second, 2);
}

impl CalendarDateTime.format -> str {
    return self.date.format() + "T" + self.time.format();
}

impl CalendarRange.postinit {
    if self.start.format() > self.end.format() {
        raise ValueError(
            f"a range cannot end ({self.end.format()}) before it starts "
            f"({self.start.format()})",
        );
    }
}

impl CalendarRange.format -> str {
    return self.start.format() + "/" + self.end.format();
}

impl HexColor.postinit {
    digits = self.code.strip().lower();
    if digits.startswith("#") {
        digits = digits[1:];
    }
    if len(digits) not in [3, 6] or not all([c in "0123456789abcdef" for c in digits]) {
        raise ValueError(f"not a #rgb or #rrggbb colour: '{self.code}'");
    }
    if len(digits) == 3 {
        digits = digits[0] + digits[0] + digits[1] + digits[1] + digits[2] + digits[2];
    }
    self.code = "#" + digits;
}

impl HexColor.format -> str {
    return self.code;
}

impl KeyChord.postinit {
    canonical = str(input_chord(self.chord).as_str());
    if canonical == "" {
        raise ValueError(f"not a key chord: '{self.chord}'");
    }
    self.chord = canonical;
}

impl KeyChord.format -> str {
    return self.chord;
}

impl parse_date(text: str) -> CalendarDate {
    parts = numbers(text, "-", 3);
    return CalendarDate(year=parts[0], month=parts[1], day=parts[2]);
}

impl parse_time(text: str) -> ClockTime {
    count = 3 if len(text.split(":")) == 3 else 2;
    parts = numbers(text, ":", count);
    return ClockTime(
        hour=parts[0], minute=parts[1], second=parts[2] if count == 3 else 0
    );
}

impl parse_date_time(text: str) -> CalendarDateTime {
    parts = text.split("T");
    if len(parts) != 2 {
        raise ValueError(f"not a date and time: '{text}'");
    }
    return CalendarDateTime(date=parse_date(parts[0]), time=parse_time(parts[1]));
}

impl parse_range(text: str) -> CalendarRange {
    parts = text.split("/");
    if len(parts) != 2 {
        raise ValueError(f"not a range of dates: '{text}'");
    }
    return CalendarRange(start=parse_date(parts[0]), end=parse_date(parts[1]));
}
