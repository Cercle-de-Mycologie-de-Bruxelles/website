@extends('errors.error-layout')

@section('code', '500')
@section('reason', "Erreur interne du serveur")
@section('comment', "Aie, un souci imprévu du côté serveur. Le développeur aurait quand même pu faire des tests...")
@section('instruction', 'Veuillez patienter quelques minutes, la page sera bientôt de retour.')
@section('signal')
    Si le problème persiste, vous pouvez nous signaler l'erreur en envoyant un message à <a
            href="mailto:support@cercle-myco-bruxelles.be">support@cercle-myco-bruxelles.be</a>
@endsection