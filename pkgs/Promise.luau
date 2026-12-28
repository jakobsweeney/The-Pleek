type PromiseStatus = "Started" | "Resolved" | "Rejected" | "Cancelled"
type FinallyStatus = "Resolved" | "Rejected" | "Cancelled"
type PromiseLike<T...> = { expect: (self: PromiseLike<T...>) -> T..., [any]: any }

-- stylua: ignore start
type PromiseExhausted = {
	andThen: <T2...>(
		self: PromiseLike<...any>,
		successHandler: ((...any) -> T2...)?,
		failureHandler: ((...any) -> T2...)?
	) -> PromiseExhausted,
	andThenCall: <A..., T2...>(
		self: PromiseLike<...any>,
		callback: (A...) -> T2...,
		A...
	) -> PromiseExhausted,
	andThenReturn: <T2...>(self: PromiseLike<...any>, T2...) -> PromiseExhausted,
	cancel: (self: PromiseLike<...any>) -> (),
	catch: <T2...>(
		self: PromiseLike<...any>,
		failureHandler: (...any) -> T2...
	) -> PromiseExhausted,
	expect: (self: PromiseLike<...any>) -> ...any,
	finally: <T2...>(self: PromiseLike<...any>, (status: FinallyStatus) -> T2...) -> PromiseExhausted,
	getStatus: (self: PromiseLike<...any>) -> PromiseStatus,
	now: (self: PromiseLike<...any>, rejectionValue: any?) -> PromiseExhausted
}
type Promise8<T...> = {
	andThen: <T2...>(
		self: PromiseLike<T...>,
		successHandler: ((T...) -> T2...)?,
		failureHandler: ((...any) -> T2...)?
	) -> PromiseExhausted,
	andThenCall: <A..., T2...>(
		self: PromiseLike<T...>,
		callback: (A...) -> T2...,
		A...
	) -> PromiseExhausted,
	andThenReturn: <T2...>(self: PromiseLike<T...>, T2...) -> PromiseExhausted,
	cancel: (self: PromiseLike<T...>) -> (),
	catch: <T2...>(
		self: PromiseLike<T...>,
		failureHandler: (...any) -> T2...
	) -> PromiseExhausted,
	expect: (self: PromiseLike<T...>) -> T...,
	finally: <T2...>(self: PromiseLike<T...>, (status: FinallyStatus) -> T2...) -> PromiseExhausted,
	getStatus: (self: PromiseLike<T...>) -> PromiseStatus,
	now: (self: PromiseLike<T...>, rejectionValue: any?) -> Promise8<T...>
}
type Promise7<T...> = {
	andThen: <T2...>(
		self: PromiseLike<T...>,
		successHandler: ((T...) -> T2...)?,
		failureHandler: ((...any) -> T2...)?
	) -> Promise8<T2...>,
	andThenCall: <A..., T2...>(
		self: PromiseLike<T...>,
		callback: (A...) -> T2...,
		A...
	) -> Promise8<T2...>,
	andThenReturn: <T2...>(self: PromiseLike<T...>, T2...) -> Promise8<T2...>,
	cancel: (self: PromiseLike<T...>) -> (),
	catch: <T2...>(
		self: PromiseLike<T...>,
		failureHandler: (...any) -> T2...
	) -> Promise8<T2...>,
	expect: (self: PromiseLike<T...>) -> T...,
	finally: <T2...>(self: PromiseLike<T...>, (status: FinallyStatus) -> T2...) -> Promise8<T2...>,
	getStatus: (self: PromiseLike<T...>) -> PromiseStatus,
	now: (self: PromiseLike<T...>, rejectionValue: any?) -> Promise7<T...>
}
type Promise6<T...> = {
	andThen: <T2...>(
		self: PromiseLike<T...>,
		successHandler: ((T...) -> T2...)?,
		failureHandler: ((...any) -> T2...)?
	) -> Promise7<T2...>,
	andThenCall: <A..., T2...>(
		self: PromiseLike<T...>,
		callback: (A...) -> T2...,
		A...
	) -> Promise7<T2...>,
	andThenReturn: <T2...>(self: PromiseLike<T...>, T2...) -> Promise7<T2...>,
	cancel: (self: PromiseLike<T...>) -> (),
	catch: <T2...>(
		self: PromiseLike<T...>,
		failureHandler: (...any) -> T2...
	) -> Promise7<T2...>,

	expect: (self: PromiseLike<T...>) -> T...,
	await: (self: PromiseLike<T...>) -> (boolean, T...),
	awaitStatus: (self: PromiseLike<T...>) -> (FinallyStatus, T...),

	finally: <T2...>(self: PromiseLike<T...>, (status: FinallyStatus) -> T2...) -> Promise7<T2...>,
	getStatus: (self: PromiseLike<T...>) -> PromiseStatus,
	now: (self: PromiseLike<T...>, rejectionValue: any?) -> Promise6<T...>
}
type Promise5<T...> = {
	andThen: <T2...>(
		self: PromiseLike<T...>,
		successHandler: ((T...) -> T2...)?,
		failureHandler: ((...any) -> T2...)?
	) -> Promise6<T2...>,
	andThenCall: <A..., T2...>(
		self: PromiseLike<T...>,
		callback: (A...) -> T2...,
		A...
	) -> Promise6<T2...>,
	tap: <T2...>(
		self: PromiseLike<T...>,
		callback: (T...) -> ...any
	) -> Promise5<T...>,
	andThenReturn: <T2...>(self: PromiseLike<T...>, T2...) -> Promise6<T2...>,
	cancel: (self: PromiseLike<T...>) -> (),
	catch: <T2...>(
		self: PromiseLike<T...>,
		failureHandler: (...any) -> T2...
	) -> Promise6<T2...>,

	expect: (self: PromiseLike<T...>) -> T...,
	await: (self: PromiseLike<T...>) -> (boolean, T...),
	awaitStatus: (self: PromiseLike<T...>) -> (FinallyStatus, T...),

	finally: <T2...>(self: PromiseLike<T...>, (status: FinallyStatus) -> T2...) -> Promise6<T2...>,
	getStatus: (self: PromiseLike<T...>) -> PromiseStatus,
	now: (self: PromiseLike<T...>, rejectionValue: any?) -> Promise5<T...>,
	timeout: (self: PromiseLike<T...>, seconds: number, rejectionValue: any?) -> Promise5<T...>
}
type Promise4<T...> = {
	andThen: <T2...>(
		self: PromiseLike<T...>,
		successHandler: ((T...) -> T2...)?,
		failureHandler: ((...any) -> T2...)?
	) -> Promise5<T2...>,
	andThenCall: <A..., T2...>(
		self: PromiseLike<T...>,
		callback: (A...) -> T2...,
		A...
	) -> Promise5<T2...>,
	tap: <T2...>(
		self: PromiseLike<T...>,
		callback: (T...) -> ...any
	) -> Promise4<T...>,
	andThenReturn: <T2...>(self: PromiseLike<T...>, T2...) -> Promise5<T2...>,
	cancel: (self: PromiseLike<T...>) -> (),
	catch: <T2...>(
		self: PromiseLike<T...>,
		failureHandler: (...any) -> T2...
	) -> Promise5<T2...>,

	expect: (self: PromiseLike<T...>) -> T...,
	await: (self: PromiseLike<T...>) -> (boolean, T...),
	awaitStatus: (self: PromiseLike<T...>) -> (FinallyStatus, T...),

	finally: <T2...>(self: PromiseLike<T...>, (status: FinallyStatus) -> T2...) -> Promise5<T2...>,
	getStatus: (self: PromiseLike<T...>) -> PromiseStatus,
	now: (self: PromiseLike<T...>, rejectionValue: any?) -> Promise4<T...>,
	timeout: (self: PromiseLike<T...>, seconds: number, rejectionValue: any?) -> Promise4<T...>
}
type Promise3<T...> = {
	andThen: <T2...>(
		self: PromiseLike<T...>,
		successHandler: ((T...) -> T2...)?,
		failureHandler: ((...any) -> T2...)?
	) -> Promise4<T2...>,
	andThenCall: <A..., T2...>(
		self: PromiseLike<T...>,
		callback: (A...) -> T2...,
		A...
	) -> Promise4<T2...>,
	tap: <T2...>(
		self: PromiseLike<T...>,
		callback: (T...) -> ...any
	) -> Promise3<T...>,
	andThenReturn: <T2...>(self: PromiseLike<T...>, T2...) -> Promise4<T2...>,
	cancel: (self: PromiseLike<T...>) -> (),
	catch: <T2...>(
		self: PromiseLike<T...>,
		failureHandler: (...any) -> T2...
	) -> Promise4<T2...>,

	expect: (self: PromiseLike<T...>) -> T...,
	await: (self: PromiseLike<T...>) -> (boolean, T...),
	awaitStatus: (self: PromiseLike<T...>) -> (FinallyStatus, T...),

	finally: <T2...>(self: PromiseLike<T...>, (status: FinallyStatus) -> T2...) -> Promise4<T2...>,
	getStatus: (self: PromiseLike<T...>) -> PromiseStatus,
	now: (self: PromiseLike<T...>, rejectionValue: any?) -> Promise3<T...>,
	timeout: (self: PromiseLike<T...>, seconds: number, rejectionValue: any?) -> Promise3<T...>
}
type Promise2<T...> = {
	andThen: <T2...>(
		self: PromiseLike<T...>,
		successHandler: ((T...) -> T2...)?,
		failureHandler: ((...any) -> T2...)?
	) -> Promise3<T2...>,
	andThenCall: <A..., T2...>(
		self: PromiseLike<T...>,
		callback: (A...) -> T2...,
		A...
	) -> Promise3<T2...>,
	tap: <T2...>(
		self: PromiseLike<T...>,
		callback: (T...) -> ...any
	) -> Promise2<T...>,
	andThenReturn: <T2...>(self: PromiseLike<T...>, T2...) -> Promise3<T2...>,
	cancel: (self: PromiseLike<T...>) -> (),
	catch: <T2...>(
		self: PromiseLike<T...>,
		failureHandler: (...any) -> T2...
	) -> Promise3<T2...>,

	expect: (self: PromiseLike<T...>) -> T...,
	await: (self: PromiseLike<T...>) -> (boolean, T...),
	awaitStatus: (self: PromiseLike<T...>) -> (FinallyStatus, T...),

	finally: <T2...>(self: PromiseLike<T...>, (status: FinallyStatus) -> T2...) -> Promise3<T2...>,
	getStatus: (self: PromiseLike<T...>) -> PromiseStatus,
	now: (self: PromiseLike<T...>, rejectionValue: any?) -> Promise2<T...>,
	timeout: (self: PromiseLike<T...>, seconds: number, rejectionValue: any?) -> Promise2<T...>
}
export type Promise<T...> = {
	andThen: <T2...>(
		self: PromiseLike<T...>,
		successHandler: ((T...) -> T2...)?,
		failureHandler: ((...any) -> T2...)?
	) -> Promise2<T2...>,
	andThenCall: <A..., T2...>(
		self: PromiseLike<T...>,
		callback: (A...) -> T2...,
		A...
	) -> Promise2<T2...>,
	tap: <T2...>(
		self: PromiseLike<T...>,
		callback: (T...) -> ...any
	) -> Promise<T...>,
	andThenReturn: <T2...>(self: PromiseLike<T...>, T2...) -> Promise2<T2...>,
	cancel: (self: PromiseLike<T...>) -> (),
	catch: <T2...>(
		self: PromiseLike<T...>,
		failureHandler: (...any) -> T2...
	) -> Promise2<T2...>,

	expect: (self: PromiseLike<T...>) -> T...,
	await: (self: PromiseLike<T...>) -> (boolean, T...),
	awaitStatus: (self: PromiseLike<T...>) -> (FinallyStatus, T...),

	finally: <T2...>(self: PromiseLike<T...>, (status: FinallyStatus) -> T2...) -> Promise2<T2...>,
	getStatus: (self: PromiseLike<T...>) -> PromiseStatus,
	now: (self: PromiseLike<T...>, rejectionValue: any?) -> Promise<T...>,
	timeout: (self: PromiseLike<T...>, seconds: number, rejectionValue: any?) -> Promise<T...>
}
type _AnyPromise = {
	andThen: <T2...>(
		self: PromiseLike<...any>,
		successHandler: ((...any) -> T2...)?,
		failureHandler: ((...any) -> T2...)?
	) -> any,
	andThenCall: <A..., T2...>(
		self: PromiseLike<...any>,
		callback: (A...) -> T2...,
		A...
	) -> any,
	tap: <A..., T2...>(
		self: PromiseLike<...any>,
		callback: (A...) -> ...any
	) -> _AnyPromise,
	andThenReturn: <T2...>(self: PromiseLike<...any>, T2...) -> any,
	cancel: (self: PromiseLike<...any>) -> (),
	catch: <T2...>(
		self: PromiseLike<...any>,
		failureHandler: (...any) -> T2...
	) -> any,
	expect: (self: PromiseLike<...any>) -> ...any,
	finally: <T2...>(self: PromiseLike<...any>, (status: "Resolved" | "Rejected" | "Cancelled") -> T2...) -> any,
	getStatus: (self: PromiseLike<...any>) -> PromiseStatus,
	now: (self: PromiseLike<...any>, rejectionValue: any?) -> _AnyPromise,
	timeout: (self: PromiseLike<...any>, seconds: number, rejectionValue: any?) -> _AnyPromise
}

export type AnyPromise = _AnyPromise

type SIGNAL<T...> = RBXScriptSignal<T...>

type predicate<T...> = (T...) -> boolean

export type PromiseLib = {
	Status: {
		Started: "Started",
		Resolved: "Resolved",
		Rejected: "Rejected",
		Cancelled: "Cancelled",
	},

	each: <T, U>(list: { T | PromiseLike<T> }, callback: (value: T, index: number) -> U | Promise<U>) -> Promise<{ U }>,

	promisify: <T..., args...>(callback: (args...) -> T...) -> (args...) -> Promise<T...>,
	
	any: (promises: { PromiseLike<any> }) -> Promise<any>,
	allSettled: (promises: { PromiseLike<any> }) -> Promise<{ PromiseStatus }>,

	all: (promises: { PromiseLike<any> }) -> Promise<{ any }>,
	delay: (seconds: number) -> Promise<number>,
	fromEvent: <T...>(event: SIGNAL<T...>, predicate: predicate<T...>?) -> Promise<T...>,
	new: <T...>((
		resolve: (T...) -> (),
		reject: (...any) -> (),
		onCancel: ((abortHandler: (() -> ())?) -> boolean) -> ()
	) -> ()) -> Promise<T...>,
	resolve: <T...>(T...) -> Promise<T...>,
	try: <T..., args...>(callback: (args...) -> T..., args...) -> Promise<T...>,
}
-- stylua: ignore end


return require(script.Parent._Index["evaera_promise@4.0.0"].promise) :: PromiseLib
