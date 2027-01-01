//! Toys from Terra Incognita, whole. The app says which one, by name, with
//! `toys_choose`, then uses the same C functions as any of Terra's toys (`toy.h`).

use std::ffi::{c_char, CStr};
use std::sync::Mutex;
use toy_kit::{info, switches::Switch, About, Ctx, PointerEvent, Senses, Synth, Toy};

static CHOSEN: Mutex<String> = Mutex::new(String::new());

/// Which toy the next `toy_new` opens, by its name in `open`. An unknown one doesn't open.
///
/// # Safety
/// `name` is a C string.
#[no_mangle]
pub unsafe extern "C" fn toys_choose(name: *const c_char) {
    if let Ok(mut chosen) = CHOSEN.lock() {
        *chosen = CStr::from_ptr(name).to_string_lossy().into_owned();
    }
}

/// Every toy there is here. Another is its line in Cargo.toml and a line here (README, "Adding a meditation").
fn open(name: &str, ctx: &mut Ctx) -> anyhow::Result<Box<dyn Calls>> {
    Ok(match name {
        "minarets" => Box::new(minarets::Minarets::new(ctx)?),
        "bay" => Box::new(biobay::MosquitoBay::new(ctx)?),
        _ => anyhow::bail!("no toy called {name}"),
    })
}

/// The one that is open. Everything it is asked goes straight to it.
pub struct Held(Box<dyn Calls>);

macro_rules! calls {
    ($( fn $name:ident(&$($mu:ident)? $(, $a:ident: $t:ty)*) $(-> $r:ty)?; )*) => {
        /// `Toy`, as a trait an object can have.
        trait Calls: 'static { $( fn $name(&$($mu)? self $(, $a: $t)*) $(-> $r)?; )* }
        impl<T: Toy> Calls for T { $( fn $name(&$($mu)? self $(, $a: $t)*) $(-> $r)? { Toy::$name(self $(, $a)*) } )* }
        impl Toy for Held {
            fn new(ctx: &mut Ctx) -> anyhow::Result<Self> {
                let name = CHOSEN.lock().map(|n| n.clone()).unwrap_or_default();
                Ok(Held(open(&name, ctx)?))
            }
            $( fn $name(&$($mu)? self $(, $a: $t)*) $(-> $r)? { self.0.$name($($a),*) } )*
        }
    };
}
calls! {
    fn resize(&mut, ctx: &mut Ctx);
    fn pointer(&mut, ctx: &mut Ctx, e: PointerEvent);
    fn update(&mut, ctx: &mut Ctx, t: f64, dt: f64);
    fn warm(&mut, ctx: &mut Ctx) -> bool;
    fn draw(&mut, ctx: &mut Ctx, target: &wgpu::TextureView);
    fn synth(&mut) -> Option<Box<dyn Synth>>;
    fn shaken(&mut, ctx: &mut Ctx);
    fn settings(&mut, ctx: &mut Ctx);
    fn save(&) -> Option<String>;
    fn restore(&mut, ctx: &mut Ctx, saved: &str);
    fn demo(&, ctx: &Ctx) -> Option<info::Demo>;
    fn rules(&) -> Option<info::Rules>;
    fn style(&) -> Option<info::Style>;
    fn origins(&) -> Option<info::Rules>;
    fn museum(&) -> Vec<info::Exhibit>;
    fn switches(&) -> Vec<Switch>;
    fn set_switch(&mut, ctx: &mut Ctx, i: usize, on: bool);
    fn info_at_start(&) -> bool;
    fn buttons(&, ctx: &Ctx) -> Vec<(String, [f64; 2])>;
    fn press(&mut, ctx: &mut Ctx, i: usize, t: f64);
    fn title(&) -> Option<String>;
    fn about(&, ctx: &Ctx) -> Option<About>;
    fn senses(&) -> Senses;
    fn calm(&) -> bool;
    fn paused(&mut);
}

toy_kit::ios_shell!(host Held);
