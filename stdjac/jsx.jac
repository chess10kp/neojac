"""JSX's types as a JS space's program says them: an element, a page, a layout, and a
`Ref`."""

obj JsxElement {}

type JsxPage = JsxElement;

type JsxLayout = JsxElement;

obj Ref[T] {
    has current: T | None = None;
}

def new(cls: any, *args: any) -> any;
