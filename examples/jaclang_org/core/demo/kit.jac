"""The UI demo's plain building blocks: a card, a line, a title, a label and a button,
with their stylesheet."""

import "./demo.css";

def Card(children: any) -> JsxElement;

def Line(children: any) -> JsxElement;

def Title(children: any) -> JsxElement;

def Label(children: any) -> JsxElement;

def Btn(label: str, press: Callable) -> JsxElement;
