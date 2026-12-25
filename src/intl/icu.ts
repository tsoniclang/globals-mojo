// All services on one thread share the same ICU installation.
export declare class NativeIntl implements ImplicitlyCopyable {
    private constructor();
}

export declare function intl(): NativeIntl;
