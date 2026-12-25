//! The retained tree a Jac view places: static elements, and nodes built at each view pass from
//! live state (text boxes, lists, widgets).

use super::*;

/// What a node is built from at each view pass.
pub(crate) struct ScenePass<'a> {
    pub(crate) app: &'a App,
    pub(crate) cx: &'a mut Cx<App>,
    /// Popups and panels drawn above the whole window, in the order placed.
    pub(crate) layer: Vec<El>,
}

enum SceneChild {
    Static(El),
    Layer(El),
    Branch(ComponentScene),
    Built(std::rc::Rc<dyn Fn(&mut ScenePass) -> El>),
    Window(std::rc::Rc<SceneWindow>),
}

/// A further window the scene asks for, and what it shows.
pub(crate) struct SceneWindow {
    pub(crate) key: String,
    pub(crate) title: String,
    pub(crate) size: (f32, f32),
    pub(crate) scene: ComponentScene,
    pub(crate) on_close: Option<std::rc::Rc<dyn Fn() -> i64>>,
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

    /// Asks for a further window showing `content`, open while this stays in the scene.
    /// With `controlled`, closing it only calls `on_close`.
    #[allow(clippy::too_many_arguments)]
    pub fn window(
        mut self,
        key: &str,
        title: &str,
        width: f64,
        height: f64,
        content: ComponentScene,
        controlled: bool,
        on_close: impl Fn() -> i64 + 'static,
    ) -> Self {
        let on_close: Option<std::rc::Rc<dyn Fn() -> i64>> =
            if controlled { Some(std::rc::Rc::new(on_close)) } else { None };
        self.children.push(SceneChild::Window(std::rc::Rc::new(SceneWindow {
            key: key.to_string(),
            title: title.to_string(),
            size: (width.max(1.0) as f32, height.max(1.0) as f32),
            scene: content,
            on_close,
        })));
        self
    }

    pub(crate) fn windows<'a>(&'a self, found: &mut Vec<&'a SceneWindow>) {
        for child in &self.children {
            match child {
                SceneChild::Branch(branch) => branch.windows(found),
                SceneChild::Window(window) => {
                    found.push(window);
                    window.scene.windows(found);
                }
                _ => {}
            }
        }
    }

    /// Adds a node built at each view pass, for what reads live state.
    pub(crate) fn built(mut self, build: impl Fn(&mut ScenePass) -> El + 'static) -> Self {
        self.children.push(SceneChild::Built(std::rc::Rc::new(build)));
        self
    }

    pub(crate) fn render(&self, paint: &mut ScenePass) -> El {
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
                SceneChild::Window(_) => continue,
            };
            tree = tree.child(element);
        }
        tree
    }
}
