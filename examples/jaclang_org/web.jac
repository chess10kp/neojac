"""The site's root component, with the global and brand stylesheets every page is drawn
with."""

import "./eco/web/global.css";
import "./core/site/styles/site.css";
import "./core/site/styles/brand.css";

def:pub app(children: any) -> JsxElement;
