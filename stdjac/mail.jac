"""The bound `mail` plugin, opened once for the program and handed to what sends
mail."""

import from mail.contract { Mailer }

glob _mail: list[dyn Mailer] = [];
def mailer -> dyn Mailer;
