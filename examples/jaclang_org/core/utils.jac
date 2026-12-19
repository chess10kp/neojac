"""`cn`: CSS class names joined by clsx, with Tailwind's conflicting classes resolved by
tailwind-merge."""

import from "clsx" { clsx }
import from "tailwind-merge" { twMerge }

def cn(*inputs: any) -> str;
