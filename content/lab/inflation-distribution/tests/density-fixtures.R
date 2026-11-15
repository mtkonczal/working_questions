# Numerical reference, not a mirror of browser implementation. R owns estimator.
suppressPackageStartupMessages(library(jsonlite))
sets <- list(regular=c(-.12,-.03,-.015,0,.01,.02,.03,.041,.08,.14), ties=c(0,0,0,.02,.02,.04,.08,.08),heavy=c(-8,-.4,0,.001,.02,.1,.9,20),two=c(-.02,.08),constant=rep(.03,5),zero=rep(0,5))
cases <- list()
for(nm in names(sets)) for(trim in c(0,3,25,49,50)) {
 a<-sets[[nm]];q<-quantile(a,c(trim,100-trim)/100,type=7);a<-a[a>=q[1]&a<=q[2]]
 for(k in c('gaussian','epanechnikov','rectangular','triangular','biweight','cosine','optcosine')) {
  r<-list(name=nm,values=sets[[nm]],trim=trim,kernel=k,retained=a)
  if(length(a)<2) r$error<-TRUE else {
    # Explicit pooled retained range matches ggplot StatDensity trim=FALSE.
    from<-min(-.2,min(a));to<-max(.3,max(a));d<-density(a,kernel=k,from=from,to=to,n=512,old.coords=FALSE)
    r<-c(r,list(from=from,to=to,bw=d$bw,x=d$x,y=d$y))
  }
  cases[[length(cases)+1]]<-r
 }
}
write_json(list(r_version=as.character(getRversion()),stats_version=as.character(packageVersion('stats')),cases=cases),commandArgs(TRUE)[1],digits=NA,auto_unbox=TRUE,pretty=FALSE)
