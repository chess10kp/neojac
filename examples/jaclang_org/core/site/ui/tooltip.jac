"""Tooltip parts over Radix's: the provider, the tooltip, its trigger and its
content."""

import from "radix-ui" { Tooltip as TooltipPrimitive }

def:pub TooltipProvider(**kwargs: any) -> JsxElement;

def:pub Tooltip(**kwargs: any) -> JsxElement;

def:pub TooltipTrigger(**kwargs: any) -> JsxElement;

def:pub TooltipContent(**kwargs: any) -> JsxElement;
