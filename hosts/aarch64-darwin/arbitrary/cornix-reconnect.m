#import <AppKit/AppKit.h>
#import <CoreBluetooth/CoreBluetooth.h>

// CoreBluetooth's identifier for this pairing on arbitrary. Never scan or pair.
static NSString *const cornixID = @"47A03561-6533-8FDE-71C1-42FC0C8B4771";

@interface Cornix : NSObject <CBCentralManagerDelegate>
@property(nonatomic, strong) CBCentralManager *manager;
@property(nonatomic, strong) CBPeripheral *target;
@end

@implementation Cornix
- (void)wake:(NSNotification *)note {
    if (self.manager) return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [self performSelector:@selector(check) withObject:nil afterDelay:3];
}

- (void)check {
    self.manager = [[CBCentralManager alloc] initWithDelegate:self queue:nil options:@{
        CBCentralManagerOptionShowPowerAlertKey: @NO
    }];
    [self performSelector:@selector(timeout) withObject:nil afterDelay:20];
}

- (void)finish {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    self.manager.delegate = nil;
    if (self.target) [self.manager cancelPeripheralConnection:self.target];
    self.target = nil;
    self.manager = nil;
}

- (void)sleep:(NSNotification *)note {
    [self finish];
}

- (void)timeout {
    NSLog(@"Cornix check timed out");
    [self finish];
}

- (void)centralManagerDidUpdateState:(CBCentralManager *)central {
    if (central != self.manager) return;
    if (central.state == CBManagerStateUnknown || central.state == CBManagerStateResetting) return;
    if (central.state != CBManagerStatePoweredOn) {
        NSLog(@"Bluetooth unavailable (state %ld)", (long)central.state);
        [self finish];
        return;
    }
    if (self.target) return;

    // Peripheral.state alone doesn't reflect connections held by macOS.
    NSUUID *identifier = [[NSUUID alloc] initWithUUIDString:cornixID];
    NSArray *services = @[[CBUUID UUIDWithString:@"1812"], [CBUUID UUIDWithString:@"180F"]];
    for (CBPeripheral *device in [central retrieveConnectedPeripheralsWithServices:services]) {
        if ([device.identifier isEqual:identifier]) {
            NSLog(@"Cornix already connected");
            [self finish];
            return;
        }
    }
    self.target = [central retrievePeripheralsWithIdentifiers:@[identifier]].firstObject;
    if (!self.target) {
        NSLog(@"Saved Cornix identifier unavailable");
        [self finish];
        return;
    }
    NSLog(@"Requesting Cornix connection");
    [central connectPeripheral:self.target options:nil];
}

- (void)centralManager:(CBCentralManager *)central didConnectPeripheral:(CBPeripheral *)device {
    if (central != self.manager) return;
    NSLog(@"Cornix connected");
    // Give the macOS keyboard service time to take over, as in the manual helper.
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [self performSelector:@selector(finish) withObject:nil afterDelay:5];
}

- (void)centralManager:(CBCentralManager *)central didFailToConnectPeripheral:(CBPeripheral *)device
                 error:(NSError *)error {
    if (central != self.manager) return;
    NSLog(@"Cornix connection failed: %@", error);
    [self finish];
}
@end

int main(void) {
    @autoreleasepool {
        Cornix *cornix = [Cornix new];
        NSNotificationCenter *events = NSWorkspace.sharedWorkspace.notificationCenter;
        [events addObserver:cornix selector:@selector(wake:) name:NSWorkspaceScreensDidWakeNotification object:nil];
        [events addObserver:cornix selector:@selector(sleep:) name:NSWorkspaceScreensDidSleepNotification object:nil];

        // Allow a manual check while the screen is already awake via launchctl kill SIGUSR1.
        signal(SIGUSR1, SIG_IGN);
        dispatch_source_t trigger = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGUSR1, 0, dispatch_get_main_queue());
        dispatch_source_set_event_handler(trigger, ^{ [cornix wake:nil]; });
        dispatch_resume(trigger);
        NSLog(@"Waiting for display wake");
        [NSRunLoop.mainRunLoop run];
        dispatch_source_cancel(trigger);
    }
    return 0;
}
