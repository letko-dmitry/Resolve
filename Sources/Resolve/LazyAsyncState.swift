//
//  LazyAsyncState.swift
//  Resolve
//
//  Created by Dzmitry Letko on 28/10/2026.
//

// The state of a lazily computed async value, shared by `LazyAsync`, `LazyAsyncThrowable`, `Registration` and
// `RegistrationThrowable`: the factory until the first call, then the `Task` running it, then the value it produced.
@usableFromInline
enum LazyAsyncState<Factory: Sendable, Value: Sendable, Failure: Error>: Sendable {
    case resolvable(Factory)
    case resolving(Task<Value, Failure>)
    case resolved(Value)
}

extension LazyAsyncState {
    // `start` and `resolution` switch over `consume self` and put a state back on every path: a switch over `self`
    // would copy the whole state – through value witnesses when the value is an existential – and destroy the copy.

    // Starts the factory's task unless something has started it already.
    @export(implementation)
    mutating func start(_ start: (Factory) -> Task<Value, Failure>) {
        switch consume self {
        case .resolvable(let factory): self = .resolving(start(factory))
        case let state: self = state
        }
    }

    // The value, or the task to await for it. Every caller that awaits the task stores its value before returning it, so
    // whoever has awaited finds it in the state: with one caller storing for all, another could return first. The store is
    // outside the lock and never the task's own: an executor may run a new task in place, while the lock is still held,
    // and the task taking the lock again would deadlock.
    @export(implementation)
    mutating func resolution(_ start: (Factory) -> Task<Value, Failure>) -> Resolution<Value, Failure> {
        switch consume self {
        case .resolvable(let factory):
            let task = start(factory)

            self = .resolving(task)

            return .task(task)

        case .resolving(let task):
            self = .resolving(task)

            return .task(task)

        case .resolved(let value):
            self = .resolved(value)

            return .value(value)
        }
    }

    @export(implementation)
    var value: Value? {
        switch self {
        case .resolvable, .resolving: nil
        case .resolved(let value): value
        }
    }
}
