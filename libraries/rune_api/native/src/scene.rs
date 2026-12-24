//! The retained tree a Jac view places: static elements, and nodes built at each view pass from
//! live state (text boxes, lists, widgets).

use super::*;

/// What a node is built from at each view pass.
pub(crate) struct Paint<'a> {
    pub(crate) app: &'a App,
    pub(crate) cx: &'a mut Cx<App>,
    /// Popups and panels drawn above the whole window, in the order placed.
    pub(crate) layer: Vec<El>,
}

enum SceneChild {
    Static(El),
    Layer(El),
    Branch(ComponentScene),
    Built(std::rc::Rc<dyn Fn(&mut Paint) -> El>),
}

pub struct ComponentScene {
    base: El,
    children: Vec<SceneChild>,
}

impl ComponentScene {
    pub fn new(base: El) -> Self {
        Self { base, children: Vec::new() }
    }

    pub fn child(mut self, element: El) -> Self {
        self.children.push(SceneChild::Static(element));
        self
    }

    pub fn branch(mut self, branch: ComponentScene) -> Self {
        self.children.push(SceneChild::Branch(branch));
        self
    }

    /// Draws `element` above the whole window.
    pub fn layer(mut self, element: El) -> Self {
        self.children.push(SceneChild::Layer(element));
        self
    }

    /// Adds a node built at each view pass, for what reads live state.
    pub(crate) fn built(mut self, build: impl Fn(&mut Paint) -> El + 'static) -> Self {
        self.children.push(SceneChild::Built(std::rc::Rc::new(build)));
        self
    }

    pub(crate) fn render(&self, paint: &mut Paint) -> El {
        let mut tree = self.base.clone();
        for child in &self.children {
            let element = match child {
                SceneChild::Static(el) => el.clone(),
                SceneChild::Layer(el) => {
                    paint.layer.push(el.clone());
                    continue;
                }
                SceneChild::Branch(branch) => branch.render(paint),
                SceneChild::Built(build) => build(paint),
            };
            tree = tree.child(element);
        }
        tree
    }
}
