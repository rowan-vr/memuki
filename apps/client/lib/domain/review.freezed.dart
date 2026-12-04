// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'review.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$ReviewEvent {

 ReviewEventId get id; StudyCardId get studyCardId; ReviewEventKind get kind; DateTime get at;/// The reviewing device's offset from UTC at [at]. Study-day boundaries
/// are computed in this offset, so every device rebuilds the same state.
 Duration get utcOffset;/// The card's phase before the event, e.g. whether a review was of a new,
/// learning, or review card. Derivable by replay, but recorded so queues
/// and statistics do not need to replay history.
 StudyCardState get stateBefore; Grade? get grade; Duration? get responseTime; DateTime? get dueBefore; DateTime? get dueAfter; ReviewEventId? get undoneEventId;/// The state a reschedule sets, due at [dueAfter].
 RescheduledState? get rescheduledTo; String get schedulerId; int get schedulerVersion;/// The preset settings the event was recorded with.
 PresetVersionId get presetVersionId;
/// Create a copy of ReviewEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ReviewEventCopyWith<ReviewEvent> get copyWith => _$ReviewEventCopyWithImpl<ReviewEvent>(this as ReviewEvent, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as ReviewEvent;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ReviewEvent&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.studyCardId, _this.studyCardId) || other.studyCardId == _this.studyCardId)&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.at, _this.at) || other.at == _this.at)&&(identical(other.utcOffset, _this.utcOffset) || other.utcOffset == _this.utcOffset)&&(identical(other.stateBefore, _this.stateBefore) || other.stateBefore == _this.stateBefore)&&(identical(other.grade, _this.grade) || other.grade == _this.grade)&&(identical(other.responseTime, _this.responseTime) || other.responseTime == _this.responseTime)&&(identical(other.dueBefore, _this.dueBefore) || other.dueBefore == _this.dueBefore)&&(identical(other.dueAfter, _this.dueAfter) || other.dueAfter == _this.dueAfter)&&(identical(other.undoneEventId, _this.undoneEventId) || other.undoneEventId == _this.undoneEventId)&&(identical(other.rescheduledTo, _this.rescheduledTo) || other.rescheduledTo == _this.rescheduledTo)&&(identical(other.schedulerId, _this.schedulerId) || other.schedulerId == _this.schedulerId)&&(identical(other.schedulerVersion, _this.schedulerVersion) || other.schedulerVersion == _this.schedulerVersion)&&(identical(other.presetVersionId, _this.presetVersionId) || other.presetVersionId == _this.presetVersionId));
}


@override
int get hashCode {
  final _this = this as ReviewEvent;
  return Object.hash(runtimeType,_this.id,_this.studyCardId,_this.kind,_this.at,_this.utcOffset,_this.stateBefore,_this.grade,_this.responseTime,_this.dueBefore,_this.dueAfter,_this.undoneEventId,_this.rescheduledTo,_this.schedulerId,_this.schedulerVersion,_this.presetVersionId);
}

@override
String toString() {
  final _this = this as ReviewEvent;
  return 'ReviewEvent(id: ${_this.id}, studyCardId: ${_this.studyCardId}, kind: ${_this.kind}, at: ${_this.at}, utcOffset: ${_this.utcOffset}, stateBefore: ${_this.stateBefore}, grade: ${_this.grade}, responseTime: ${_this.responseTime}, dueBefore: ${_this.dueBefore}, dueAfter: ${_this.dueAfter}, undoneEventId: ${_this.undoneEventId}, rescheduledTo: ${_this.rescheduledTo}, schedulerId: ${_this.schedulerId}, schedulerVersion: ${_this.schedulerVersion}, presetVersionId: ${_this.presetVersionId})';
}


}

/// @nodoc
abstract mixin class $ReviewEventCopyWith<$Res>  {
  factory $ReviewEventCopyWith(ReviewEvent value, $Res Function(ReviewEvent) _then) = _$ReviewEventCopyWithImpl;
@useResult
$Res call({
 ReviewEventId id, StudyCardId studyCardId, ReviewEventKind kind, DateTime at, Duration utcOffset, StudyCardState stateBefore, Grade? grade, Duration? responseTime, DateTime? dueBefore, DateTime? dueAfter, ReviewEventId? undoneEventId, RescheduledState? rescheduledTo, String schedulerId, int schedulerVersion, PresetVersionId presetVersionId
});


$RescheduledStateCopyWith<$Res>? get rescheduledTo;

}
/// @nodoc
class _$ReviewEventCopyWithImpl<$Res>
    implements $ReviewEventCopyWith<$Res> {
  _$ReviewEventCopyWithImpl(this._self, this._then);

  final ReviewEvent _self;
  final $Res Function(ReviewEvent) _then;

/// Create a copy of ReviewEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? studyCardId = null,Object? kind = null,Object? at = null,Object? utcOffset = null,Object? stateBefore = null,Object? grade = freezed,Object? responseTime = freezed,Object? dueBefore = freezed,Object? dueAfter = freezed,Object? undoneEventId = freezed,Object? rescheduledTo = freezed,Object? schedulerId = null,Object? schedulerVersion = null,Object? presetVersionId = null,}) {
  return _then(ReviewEvent(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as ReviewEventId,studyCardId: null == studyCardId ? _self.studyCardId : studyCardId // ignore: cast_nullable_to_non_nullable
as StudyCardId,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as ReviewEventKind,at: null == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as DateTime,utcOffset: null == utcOffset ? _self.utcOffset : utcOffset // ignore: cast_nullable_to_non_nullable
as Duration,stateBefore: null == stateBefore ? _self.stateBefore : stateBefore // ignore: cast_nullable_to_non_nullable
as StudyCardState,grade: freezed == grade ? _self.grade : grade // ignore: cast_nullable_to_non_nullable
as Grade?,responseTime: freezed == responseTime ? _self.responseTime : responseTime // ignore: cast_nullable_to_non_nullable
as Duration?,dueBefore: freezed == dueBefore ? _self.dueBefore : dueBefore // ignore: cast_nullable_to_non_nullable
as DateTime?,dueAfter: freezed == dueAfter ? _self.dueAfter : dueAfter // ignore: cast_nullable_to_non_nullable
as DateTime?,undoneEventId: freezed == undoneEventId ? _self.undoneEventId : undoneEventId // ignore: cast_nullable_to_non_nullable
as ReviewEventId?,rescheduledTo: freezed == rescheduledTo ? _self.rescheduledTo : rescheduledTo // ignore: cast_nullable_to_non_nullable
as RescheduledState?,schedulerId: null == schedulerId ? _self.schedulerId : schedulerId // ignore: cast_nullable_to_non_nullable
as String,schedulerVersion: null == schedulerVersion ? _self.schedulerVersion : schedulerVersion // ignore: cast_nullable_to_non_nullable
as int,presetVersionId: null == presetVersionId ? _self.presetVersionId : presetVersionId // ignore: cast_nullable_to_non_nullable
as PresetVersionId,
  ));
}
/// Create a copy of ReviewEvent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$RescheduledStateCopyWith<$Res>? get rescheduledTo {
    if (_self.rescheduledTo == null) {
    return null;
  }

  return $RescheduledStateCopyWith<$Res>(_self.rescheduledTo!, (value) {
    return _then(_self.copyWith(rescheduledTo: value));
  });
}
}


/// Adds pattern-matching-related methods to [ReviewEvent].
extension ReviewEventPatterns on ReviewEvent {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ReviewEvent value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ReviewEvent() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ReviewEvent value)  $default,){
final _that = this;
switch (_that) {
case _ReviewEvent():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ReviewEvent value)?  $default,){
final _that = this;
switch (_that) {
case _ReviewEvent() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( ReviewEventId id,  StudyCardId studyCardId,  ReviewEventKind kind,  DateTime at,  Duration utcOffset,  StudyCardState stateBefore,  Grade? grade,  Duration? responseTime,  DateTime? dueBefore,  DateTime? dueAfter,  ReviewEventId? undoneEventId,  RescheduledState? rescheduledTo,  String schedulerId,  int schedulerVersion,  PresetVersionId presetVersionId)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ReviewEvent() when $default != null:
return $default(_that.id,_that.studyCardId,_that.kind,_that.at,_that.utcOffset,_that.stateBefore,_that.grade,_that.responseTime,_that.dueBefore,_that.dueAfter,_that.undoneEventId,_that.rescheduledTo,_that.schedulerId,_that.schedulerVersion,_that.presetVersionId);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( ReviewEventId id,  StudyCardId studyCardId,  ReviewEventKind kind,  DateTime at,  Duration utcOffset,  StudyCardState stateBefore,  Grade? grade,  Duration? responseTime,  DateTime? dueBefore,  DateTime? dueAfter,  ReviewEventId? undoneEventId,  RescheduledState? rescheduledTo,  String schedulerId,  int schedulerVersion,  PresetVersionId presetVersionId)  $default,) {final _that = this;
switch (_that) {
case _ReviewEvent():
return $default(_that.id,_that.studyCardId,_that.kind,_that.at,_that.utcOffset,_that.stateBefore,_that.grade,_that.responseTime,_that.dueBefore,_that.dueAfter,_that.undoneEventId,_that.rescheduledTo,_that.schedulerId,_that.schedulerVersion,_that.presetVersionId);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( ReviewEventId id,  StudyCardId studyCardId,  ReviewEventKind kind,  DateTime at,  Duration utcOffset,  StudyCardState stateBefore,  Grade? grade,  Duration? responseTime,  DateTime? dueBefore,  DateTime? dueAfter,  ReviewEventId? undoneEventId,  RescheduledState? rescheduledTo,  String schedulerId,  int schedulerVersion,  PresetVersionId presetVersionId)?  $default,) {final _that = this;
switch (_that) {
case _ReviewEvent() when $default != null:
return $default(_that.id,_that.studyCardId,_that.kind,_that.at,_that.utcOffset,_that.stateBefore,_that.grade,_that.responseTime,_that.dueBefore,_that.dueAfter,_that.undoneEventId,_that.rescheduledTo,_that.schedulerId,_that.schedulerVersion,_that.presetVersionId);case _:
  return null;

}
}

}

/// @nodoc


class _ReviewEvent extends ReviewEvent {
   _ReviewEvent({required this.id, required this.studyCardId, required this.kind, required this.at, required this.utcOffset, required this.stateBefore, this.grade, this.responseTime, this.dueBefore, this.dueAfter, this.undoneEventId, this.rescheduledTo, required this.schedulerId, required this.schedulerVersion, required this.presetVersionId}): super._();
  

@override final  ReviewEventId id;
@override final  StudyCardId studyCardId;
@override final  ReviewEventKind kind;
@override final  DateTime at;
/// The reviewing device's offset from UTC at [at]. Study-day boundaries
/// are computed in this offset, so every device rebuilds the same state.
@override final  Duration utcOffset;
/// The card's phase before the event, e.g. whether a review was of a new,
/// learning, or review card. Derivable by replay, but recorded so queues
/// and statistics do not need to replay history.
@override final  StudyCardState stateBefore;
@override final  Grade? grade;
@override final  Duration? responseTime;
@override final  DateTime? dueBefore;
@override final  DateTime? dueAfter;
@override final  ReviewEventId? undoneEventId;
/// The state a reschedule sets, due at [dueAfter].
@override final  RescheduledState? rescheduledTo;
@override final  String schedulerId;
@override final  int schedulerVersion;
/// The preset settings the event was recorded with.
@override final  PresetVersionId presetVersionId;

/// Create a copy of ReviewEvent
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ReviewEventCopyWith<_ReviewEvent> get copyWith => __$ReviewEventCopyWithImpl<_ReviewEvent>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ReviewEvent&&(identical(other.id, id) || other.id == id)&&(identical(other.studyCardId, studyCardId) || other.studyCardId == studyCardId)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.at, at) || other.at == at)&&(identical(other.utcOffset, utcOffset) || other.utcOffset == utcOffset)&&(identical(other.stateBefore, stateBefore) || other.stateBefore == stateBefore)&&(identical(other.grade, grade) || other.grade == grade)&&(identical(other.responseTime, responseTime) || other.responseTime == responseTime)&&(identical(other.dueBefore, dueBefore) || other.dueBefore == dueBefore)&&(identical(other.dueAfter, dueAfter) || other.dueAfter == dueAfter)&&(identical(other.undoneEventId, undoneEventId) || other.undoneEventId == undoneEventId)&&(identical(other.rescheduledTo, rescheduledTo) || other.rescheduledTo == rescheduledTo)&&(identical(other.schedulerId, schedulerId) || other.schedulerId == schedulerId)&&(identical(other.schedulerVersion, schedulerVersion) || other.schedulerVersion == schedulerVersion)&&(identical(other.presetVersionId, presetVersionId) || other.presetVersionId == presetVersionId));
}


@override
int get hashCode {
    return Object.hash(runtimeType,id,studyCardId,kind,at,utcOffset,stateBefore,grade,responseTime,dueBefore,dueAfter,undoneEventId,rescheduledTo,schedulerId,schedulerVersion,presetVersionId);
}

@override
String toString() {
    return 'ReviewEvent(id: $id, studyCardId: $studyCardId, kind: $kind, at: $at, utcOffset: $utcOffset, stateBefore: $stateBefore, grade: $grade, responseTime: $responseTime, dueBefore: $dueBefore, dueAfter: $dueAfter, undoneEventId: $undoneEventId, rescheduledTo: $rescheduledTo, schedulerId: $schedulerId, schedulerVersion: $schedulerVersion, presetVersionId: $presetVersionId)';
}


}

/// @nodoc
abstract mixin class _$ReviewEventCopyWith<$Res> implements $ReviewEventCopyWith<$Res> {
  factory _$ReviewEventCopyWith(_ReviewEvent value, $Res Function(_ReviewEvent) _then) = __$ReviewEventCopyWithImpl;
@override @useResult
$Res call({
 ReviewEventId id, StudyCardId studyCardId, ReviewEventKind kind, DateTime at, Duration utcOffset, StudyCardState stateBefore, Grade? grade, Duration? responseTime, DateTime? dueBefore, DateTime? dueAfter, ReviewEventId? undoneEventId, RescheduledState? rescheduledTo, String schedulerId, int schedulerVersion, PresetVersionId presetVersionId
});


@override $RescheduledStateCopyWith<$Res>? get rescheduledTo;

}
/// @nodoc
class __$ReviewEventCopyWithImpl<$Res>
    implements _$ReviewEventCopyWith<$Res> {
  __$ReviewEventCopyWithImpl(this._self, this._then);

  final _ReviewEvent _self;
  final $Res Function(_ReviewEvent) _then;

/// Create a copy of ReviewEvent
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? studyCardId = null,Object? kind = null,Object? at = null,Object? utcOffset = null,Object? stateBefore = null,Object? grade = freezed,Object? responseTime = freezed,Object? dueBefore = freezed,Object? dueAfter = freezed,Object? undoneEventId = freezed,Object? rescheduledTo = freezed,Object? schedulerId = null,Object? schedulerVersion = null,Object? presetVersionId = null,}) {
  return _then(_ReviewEvent(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as ReviewEventId,studyCardId: null == studyCardId ? _self.studyCardId : studyCardId // ignore: cast_nullable_to_non_nullable
as StudyCardId,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as ReviewEventKind,at: null == at ? _self.at : at // ignore: cast_nullable_to_non_nullable
as DateTime,utcOffset: null == utcOffset ? _self.utcOffset : utcOffset // ignore: cast_nullable_to_non_nullable
as Duration,stateBefore: null == stateBefore ? _self.stateBefore : stateBefore // ignore: cast_nullable_to_non_nullable
as StudyCardState,grade: freezed == grade ? _self.grade : grade // ignore: cast_nullable_to_non_nullable
as Grade?,responseTime: freezed == responseTime ? _self.responseTime : responseTime // ignore: cast_nullable_to_non_nullable
as Duration?,dueBefore: freezed == dueBefore ? _self.dueBefore : dueBefore // ignore: cast_nullable_to_non_nullable
as DateTime?,dueAfter: freezed == dueAfter ? _self.dueAfter : dueAfter // ignore: cast_nullable_to_non_nullable
as DateTime?,undoneEventId: freezed == undoneEventId ? _self.undoneEventId : undoneEventId // ignore: cast_nullable_to_non_nullable
as ReviewEventId?,rescheduledTo: freezed == rescheduledTo ? _self.rescheduledTo : rescheduledTo // ignore: cast_nullable_to_non_nullable
as RescheduledState?,schedulerId: null == schedulerId ? _self.schedulerId : schedulerId // ignore: cast_nullable_to_non_nullable
as String,schedulerVersion: null == schedulerVersion ? _self.schedulerVersion : schedulerVersion // ignore: cast_nullable_to_non_nullable
as int,presetVersionId: null == presetVersionId ? _self.presetVersionId : presetVersionId // ignore: cast_nullable_to_non_nullable
as PresetVersionId,
  ));
}

/// Create a copy of ReviewEvent
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$RescheduledStateCopyWith<$Res>? get rescheduledTo {
    if (_self.rescheduledTo == null) {
    return null;
  }

  return $RescheduledStateCopyWith<$Res>(_self.rescheduledTo!, (value) {
    return _then(_self.copyWith(rescheduledTo: value));
  });
}
}

/// @nodoc
mixin _$RescheduledState {

 StudyCardState get state; Duration get interval; double? get ease; int get step; int get lapses; int get reviewCount;
/// Create a copy of RescheduledState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RescheduledStateCopyWith<RescheduledState> get copyWith => _$RescheduledStateCopyWithImpl<RescheduledState>(this as RescheduledState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as RescheduledState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RescheduledState&&(identical(other.state, _this.state) || other.state == _this.state)&&(identical(other.interval, _this.interval) || other.interval == _this.interval)&&(identical(other.ease, _this.ease) || other.ease == _this.ease)&&(identical(other.step, _this.step) || other.step == _this.step)&&(identical(other.lapses, _this.lapses) || other.lapses == _this.lapses)&&(identical(other.reviewCount, _this.reviewCount) || other.reviewCount == _this.reviewCount));
}


@override
int get hashCode {
  final _this = this as RescheduledState;
  return Object.hash(runtimeType,_this.state,_this.interval,_this.ease,_this.step,_this.lapses,_this.reviewCount);
}

@override
String toString() {
  final _this = this as RescheduledState;
  return 'RescheduledState(state: ${_this.state}, interval: ${_this.interval}, ease: ${_this.ease}, step: ${_this.step}, lapses: ${_this.lapses}, reviewCount: ${_this.reviewCount})';
}


}

/// @nodoc
abstract mixin class $RescheduledStateCopyWith<$Res>  {
  factory $RescheduledStateCopyWith(RescheduledState value, $Res Function(RescheduledState) _then) = _$RescheduledStateCopyWithImpl;
@useResult
$Res call({
 StudyCardState state, Duration interval, double? ease, int step, int lapses, int reviewCount
});




}
/// @nodoc
class _$RescheduledStateCopyWithImpl<$Res>
    implements $RescheduledStateCopyWith<$Res> {
  _$RescheduledStateCopyWithImpl(this._self, this._then);

  final RescheduledState _self;
  final $Res Function(RescheduledState) _then;

/// Create a copy of RescheduledState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? state = null,Object? interval = null,Object? ease = freezed,Object? step = null,Object? lapses = null,Object? reviewCount = null,}) {
  return _then(RescheduledState(
state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as StudyCardState,interval: null == interval ? _self.interval : interval // ignore: cast_nullable_to_non_nullable
as Duration,ease: freezed == ease ? _self.ease : ease // ignore: cast_nullable_to_non_nullable
as double?,step: null == step ? _self.step : step // ignore: cast_nullable_to_non_nullable
as int,lapses: null == lapses ? _self.lapses : lapses // ignore: cast_nullable_to_non_nullable
as int,reviewCount: null == reviewCount ? _self.reviewCount : reviewCount // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [RescheduledState].
extension RescheduledStatePatterns on RescheduledState {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _RescheduledState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _RescheduledState() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _RescheduledState value)  $default,){
final _that = this;
switch (_that) {
case _RescheduledState():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _RescheduledState value)?  $default,){
final _that = this;
switch (_that) {
case _RescheduledState() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( StudyCardState state,  Duration interval,  double? ease,  int step,  int lapses,  int reviewCount)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _RescheduledState() when $default != null:
return $default(_that.state,_that.interval,_that.ease,_that.step,_that.lapses,_that.reviewCount);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( StudyCardState state,  Duration interval,  double? ease,  int step,  int lapses,  int reviewCount)  $default,) {final _that = this;
switch (_that) {
case _RescheduledState():
return $default(_that.state,_that.interval,_that.ease,_that.step,_that.lapses,_that.reviewCount);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( StudyCardState state,  Duration interval,  double? ease,  int step,  int lapses,  int reviewCount)?  $default,) {final _that = this;
switch (_that) {
case _RescheduledState() when $default != null:
return $default(_that.state,_that.interval,_that.ease,_that.step,_that.lapses,_that.reviewCount);case _:
  return null;

}
}

}

/// @nodoc


class _RescheduledState extends RescheduledState {
   _RescheduledState({required this.state, this.interval = Duration.zero, this.ease, this.step = 0, this.lapses = 0, this.reviewCount = 0}): super._();
  

@override final  StudyCardState state;
@override@JsonKey() final  Duration interval;
@override final  double? ease;
@override@JsonKey() final  int step;
@override@JsonKey() final  int lapses;
@override@JsonKey() final  int reviewCount;

/// Create a copy of RescheduledState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$RescheduledStateCopyWith<_RescheduledState> get copyWith => __$RescheduledStateCopyWithImpl<_RescheduledState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _RescheduledState&&(identical(other.state, state) || other.state == state)&&(identical(other.interval, interval) || other.interval == interval)&&(identical(other.ease, ease) || other.ease == ease)&&(identical(other.step, step) || other.step == step)&&(identical(other.lapses, lapses) || other.lapses == lapses)&&(identical(other.reviewCount, reviewCount) || other.reviewCount == reviewCount));
}


@override
int get hashCode {
    return Object.hash(runtimeType,state,interval,ease,step,lapses,reviewCount);
}

@override
String toString() {
    return 'RescheduledState(state: $state, interval: $interval, ease: $ease, step: $step, lapses: $lapses, reviewCount: $reviewCount)';
}


}

/// @nodoc
abstract mixin class _$RescheduledStateCopyWith<$Res> implements $RescheduledStateCopyWith<$Res> {
  factory _$RescheduledStateCopyWith(_RescheduledState value, $Res Function(_RescheduledState) _then) = __$RescheduledStateCopyWithImpl;
@override @useResult
$Res call({
 StudyCardState state, Duration interval, double? ease, int step, int lapses, int reviewCount
});




}
/// @nodoc
class __$RescheduledStateCopyWithImpl<$Res>
    implements _$RescheduledStateCopyWith<$Res> {
  __$RescheduledStateCopyWithImpl(this._self, this._then);

  final _RescheduledState _self;
  final $Res Function(_RescheduledState) _then;

/// Create a copy of RescheduledState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? state = null,Object? interval = null,Object? ease = freezed,Object? step = null,Object? lapses = null,Object? reviewCount = null,}) {
  return _then(_RescheduledState(
state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as StudyCardState,interval: null == interval ? _self.interval : interval // ignore: cast_nullable_to_non_nullable
as Duration,ease: freezed == ease ? _self.ease : ease // ignore: cast_nullable_to_non_nullable
as double?,step: null == step ? _self.step : step // ignore: cast_nullable_to_non_nullable
as int,lapses: null == lapses ? _self.lapses : lapses // ignore: cast_nullable_to_non_nullable
as int,reviewCount: null == reviewCount ? _self.reviewCount : reviewCount // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc
mixin _$SchedulingState {

 StudyCardId get studyCardId; StudyCardState get state;/// Null for new and burned cards.
 DateTime? get due; Duration get interval;/// SM-2-style ease multiplier; null until the card graduates.
 double? get ease;/// Index into the learning or relearning steps.
 int get step; int get lapses; int get reviewCount;/// The last action in effect this state was computed from, or null if
/// there is none, e.g. for a new card or after undoing every action.
 ReviewEventId? get lastEventId;
/// Create a copy of SchedulingState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SchedulingStateCopyWith<SchedulingState> get copyWith => _$SchedulingStateCopyWithImpl<SchedulingState>(this as SchedulingState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as SchedulingState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SchedulingState&&(identical(other.studyCardId, _this.studyCardId) || other.studyCardId == _this.studyCardId)&&(identical(other.state, _this.state) || other.state == _this.state)&&(identical(other.due, _this.due) || other.due == _this.due)&&(identical(other.interval, _this.interval) || other.interval == _this.interval)&&(identical(other.ease, _this.ease) || other.ease == _this.ease)&&(identical(other.step, _this.step) || other.step == _this.step)&&(identical(other.lapses, _this.lapses) || other.lapses == _this.lapses)&&(identical(other.reviewCount, _this.reviewCount) || other.reviewCount == _this.reviewCount)&&(identical(other.lastEventId, _this.lastEventId) || other.lastEventId == _this.lastEventId));
}


@override
int get hashCode {
  final _this = this as SchedulingState;
  return Object.hash(runtimeType,_this.studyCardId,_this.state,_this.due,_this.interval,_this.ease,_this.step,_this.lapses,_this.reviewCount,_this.lastEventId);
}

@override
String toString() {
  final _this = this as SchedulingState;
  return 'SchedulingState(studyCardId: ${_this.studyCardId}, state: ${_this.state}, due: ${_this.due}, interval: ${_this.interval}, ease: ${_this.ease}, step: ${_this.step}, lapses: ${_this.lapses}, reviewCount: ${_this.reviewCount}, lastEventId: ${_this.lastEventId})';
}


}

/// @nodoc
abstract mixin class $SchedulingStateCopyWith<$Res>  {
  factory $SchedulingStateCopyWith(SchedulingState value, $Res Function(SchedulingState) _then) = _$SchedulingStateCopyWithImpl;
@useResult
$Res call({
 StudyCardId studyCardId, StudyCardState state, DateTime? due, Duration interval, double? ease, int step, int lapses, int reviewCount, ReviewEventId? lastEventId
});




}
/// @nodoc
class _$SchedulingStateCopyWithImpl<$Res>
    implements $SchedulingStateCopyWith<$Res> {
  _$SchedulingStateCopyWithImpl(this._self, this._then);

  final SchedulingState _self;
  final $Res Function(SchedulingState) _then;

/// Create a copy of SchedulingState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? studyCardId = null,Object? state = null,Object? due = freezed,Object? interval = null,Object? ease = freezed,Object? step = null,Object? lapses = null,Object? reviewCount = null,Object? lastEventId = freezed,}) {
  return _then(SchedulingState(
studyCardId: null == studyCardId ? _self.studyCardId : studyCardId // ignore: cast_nullable_to_non_nullable
as StudyCardId,state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as StudyCardState,due: freezed == due ? _self.due : due // ignore: cast_nullable_to_non_nullable
as DateTime?,interval: null == interval ? _self.interval : interval // ignore: cast_nullable_to_non_nullable
as Duration,ease: freezed == ease ? _self.ease : ease // ignore: cast_nullable_to_non_nullable
as double?,step: null == step ? _self.step : step // ignore: cast_nullable_to_non_nullable
as int,lapses: null == lapses ? _self.lapses : lapses // ignore: cast_nullable_to_non_nullable
as int,reviewCount: null == reviewCount ? _self.reviewCount : reviewCount // ignore: cast_nullable_to_non_nullable
as int,lastEventId: freezed == lastEventId ? _self.lastEventId : lastEventId // ignore: cast_nullable_to_non_nullable
as ReviewEventId?,
  ));
}

}


/// Adds pattern-matching-related methods to [SchedulingState].
extension SchedulingStatePatterns on SchedulingState {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SchedulingState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SchedulingState() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SchedulingState value)  $default,){
final _that = this;
switch (_that) {
case _SchedulingState():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SchedulingState value)?  $default,){
final _that = this;
switch (_that) {
case _SchedulingState() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( StudyCardId studyCardId,  StudyCardState state,  DateTime? due,  Duration interval,  double? ease,  int step,  int lapses,  int reviewCount,  ReviewEventId? lastEventId)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SchedulingState() when $default != null:
return $default(_that.studyCardId,_that.state,_that.due,_that.interval,_that.ease,_that.step,_that.lapses,_that.reviewCount,_that.lastEventId);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( StudyCardId studyCardId,  StudyCardState state,  DateTime? due,  Duration interval,  double? ease,  int step,  int lapses,  int reviewCount,  ReviewEventId? lastEventId)  $default,) {final _that = this;
switch (_that) {
case _SchedulingState():
return $default(_that.studyCardId,_that.state,_that.due,_that.interval,_that.ease,_that.step,_that.lapses,_that.reviewCount,_that.lastEventId);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( StudyCardId studyCardId,  StudyCardState state,  DateTime? due,  Duration interval,  double? ease,  int step,  int lapses,  int reviewCount,  ReviewEventId? lastEventId)?  $default,) {final _that = this;
switch (_that) {
case _SchedulingState() when $default != null:
return $default(_that.studyCardId,_that.state,_that.due,_that.interval,_that.ease,_that.step,_that.lapses,_that.reviewCount,_that.lastEventId);case _:
  return null;

}
}

}

/// @nodoc


class _SchedulingState extends SchedulingState {
   _SchedulingState({required this.studyCardId, required this.state, this.due, this.interval = Duration.zero, this.ease, this.step = 0, this.lapses = 0, this.reviewCount = 0, this.lastEventId}): super._();
  

@override final  StudyCardId studyCardId;
@override final  StudyCardState state;
/// Null for new and burned cards.
@override final  DateTime? due;
@override@JsonKey() final  Duration interval;
/// SM-2-style ease multiplier; null until the card graduates.
@override final  double? ease;
/// Index into the learning or relearning steps.
@override@JsonKey() final  int step;
@override@JsonKey() final  int lapses;
@override@JsonKey() final  int reviewCount;
/// The last action in effect this state was computed from, or null if
/// there is none, e.g. for a new card or after undoing every action.
@override final  ReviewEventId? lastEventId;

/// Create a copy of SchedulingState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SchedulingStateCopyWith<_SchedulingState> get copyWith => __$SchedulingStateCopyWithImpl<_SchedulingState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SchedulingState&&(identical(other.studyCardId, studyCardId) || other.studyCardId == studyCardId)&&(identical(other.state, state) || other.state == state)&&(identical(other.due, due) || other.due == due)&&(identical(other.interval, interval) || other.interval == interval)&&(identical(other.ease, ease) || other.ease == ease)&&(identical(other.step, step) || other.step == step)&&(identical(other.lapses, lapses) || other.lapses == lapses)&&(identical(other.reviewCount, reviewCount) || other.reviewCount == reviewCount)&&(identical(other.lastEventId, lastEventId) || other.lastEventId == lastEventId));
}


@override
int get hashCode {
    return Object.hash(runtimeType,studyCardId,state,due,interval,ease,step,lapses,reviewCount,lastEventId);
}

@override
String toString() {
    return 'SchedulingState(studyCardId: $studyCardId, state: $state, due: $due, interval: $interval, ease: $ease, step: $step, lapses: $lapses, reviewCount: $reviewCount, lastEventId: $lastEventId)';
}


}

/// @nodoc
abstract mixin class _$SchedulingStateCopyWith<$Res> implements $SchedulingStateCopyWith<$Res> {
  factory _$SchedulingStateCopyWith(_SchedulingState value, $Res Function(_SchedulingState) _then) = __$SchedulingStateCopyWithImpl;
@override @useResult
$Res call({
 StudyCardId studyCardId, StudyCardState state, DateTime? due, Duration interval, double? ease, int step, int lapses, int reviewCount, ReviewEventId? lastEventId
});




}
/// @nodoc
class __$SchedulingStateCopyWithImpl<$Res>
    implements _$SchedulingStateCopyWith<$Res> {
  __$SchedulingStateCopyWithImpl(this._self, this._then);

  final _SchedulingState _self;
  final $Res Function(_SchedulingState) _then;

/// Create a copy of SchedulingState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? studyCardId = null,Object? state = null,Object? due = freezed,Object? interval = null,Object? ease = freezed,Object? step = null,Object? lapses = null,Object? reviewCount = null,Object? lastEventId = freezed,}) {
  return _then(_SchedulingState(
studyCardId: null == studyCardId ? _self.studyCardId : studyCardId // ignore: cast_nullable_to_non_nullable
as StudyCardId,state: null == state ? _self.state : state // ignore: cast_nullable_to_non_nullable
as StudyCardState,due: freezed == due ? _self.due : due // ignore: cast_nullable_to_non_nullable
as DateTime?,interval: null == interval ? _self.interval : interval // ignore: cast_nullable_to_non_nullable
as Duration,ease: freezed == ease ? _self.ease : ease // ignore: cast_nullable_to_non_nullable
as double?,step: null == step ? _self.step : step // ignore: cast_nullable_to_non_nullable
as int,lapses: null == lapses ? _self.lapses : lapses // ignore: cast_nullable_to_non_nullable
as int,reviewCount: null == reviewCount ? _self.reviewCount : reviewCount // ignore: cast_nullable_to_non_nullable
as int,lastEventId: freezed == lastEventId ? _self.lastEventId : lastEventId // ignore: cast_nullable_to_non_nullable
as ReviewEventId?,
  ));
}


}

// dart format on
