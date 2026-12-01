///|
pub extend CdfError with @debug.Debug::{to_repr}

///|
pub extend Format with Eq::{equal, not_equal}

///|
pub extend Format with @debug.Debug::{to_repr}

///|
pub extend DataType with Eq::{equal, not_equal}

///|
pub extend DataType with @debug.Debug::{to_repr}

///|
pub extend Value with Eq::{equal, not_equal}

///|
pub extend Value with @debug.Debug::{to_repr}

///|
pub extend Attribute with @debug.Debug::{to_repr}

///|
pub extend Dimension with Eq::{equal, not_equal}

///|
pub extend Dimension with @debug.Debug::{to_repr}

///|
pub extend Variable with @debug.Debug::{to_repr}

///|
pub extend Document with @debug.Debug::{to_repr}

///|
pub extend Limits with @debug.Debug::{to_repr}
