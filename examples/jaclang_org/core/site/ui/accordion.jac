"""Accordion parts over Radix's, styled for the site: the root, an item, a trigger with
arrow icons, its content."""

import from "radix-ui" { Accordion as AccordionPrimitive }

import from "@hugeicons/react" { HugeiconsIcon }
import from "@hugeicons/core-free-icons" { ArrowDownIcon, ArrowUpIcon }

def:pub Accordion(**kwargs: any) -> JsxElement;

def:pub AccordionItem(**kwargs: any) -> JsxElement;

def:pub AccordionTrigger(**kwargs: any) -> JsxElement;

def:pub AccordionContent(**kwargs: any) -> JsxElement;
