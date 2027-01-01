//! Two toys from Terra Incognita, whole: the Shaking Minarets and Mosquito Bay. The app says which one with
//! `toys_choose`, then uses the same C functions as any of Terra's toys (`toy.h`).

use std::sync::atomic::{AtomicU32, Ordering};
use toy_kit::{info, switches::Switch, About, Ctx, PointerEvent, Senses, Synth, Toy};

static CHOSEN: AtomicU32 = AtomicU32::new(0);

/// Which toy the next `toy_new` opens: 0 the minarets, 1 the bay.
#[no_mangle]
pub extern "C" fn toys_choose(which: u32) {
    CHOSEN.store(which, Ordering::SeqCst);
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
                Ok(Held(if CHOSEN.load(Ordering::SeqCst) == 1 { Box::new(biobay::MosquitoBay::new(ctx)?) } else { Box::new(minarets::Minarets::new(ctx)?) }))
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
